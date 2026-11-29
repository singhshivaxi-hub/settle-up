import { Router } from 'express';
import { z } from 'zod';
import { and, eq, inArray, isNull } from 'drizzle-orm';
import { db, type DbOrTx } from '../../db/client';
import { groupMembers, groups, users, currencies, categories } from '../../db/schema';
import { netBalances, pairwiseDebts, pairwiseToTransfers, simplifyDebts } from '../../core/ledger';
import { parse } from '../../lib/validate';
import { badRequest, forbidden } from '../../lib/errors';
import { publicUser } from '../../lib/present';
import { logActivity } from '../../lib/activity';
import { assertGroupMember, currencyTable, groupMemberIds, loadGroupLedger, toTarget } from '../../services/ledger.service';
import { ensureFriendship, personRef, resolvePerson } from '../../services/people.service';
import { buildTimeline } from '../../services/timeline';

export const router = Router();

type Money = { currency: string; amountMinor: number };
const groupTypeSchema = z.enum(['TRIP', 'HOME', 'COUPLE', 'OTHER']);
const currencyCode = z.string().trim().toUpperCase().length(3);

async function assertCurrency(code: string) {
  if (!(await db.query.currencies.findFirst({ where: eq(currencies.code, code) }))) throw badRequest(`Unsupported currency ${code}`);
}

function moneyFor(net: Map<string, Map<string, number>>, userId: string): Money[] {
  const out: Money[] = [];
  for (const [currency, m] of net) {
    const v = m.get(userId);
    if (v) out.push({ currency, amountMinor: v });
  }
  return out;
}

async function membersOf(groupId: string) {
  return db
    .select({ user: users, role: groupMembers.role, joinedAt: groupMembers.joinedAt })
    .from(groupMembers)
    .innerJoin(users, eq(users.id, groupMembers.userId))
    .where(eq(groupMembers.groupId, groupId))
    .orderBy(groupMembers.joinedAt);
}

async function addMember(groupId: string, actorId: string, ref: z.infer<typeof personRef>, tx: DbOrTx = db) {
  const person = await resolvePerson(ref, actorId, tx);
  const existing = await groupMemberIds(groupId, tx);
  if (existing.includes(person.id)) return { person, added: false };
  await tx.insert(groupMembers).values({ groupId, userId: person.id });
  // Group-mates become friends automatically (as in Splitwise)
  for (const other of existing) await ensureFriendship(person.id, other, tx);
  return { person, added: true };
}

// ---------- List ----------
router.get('/', async (req, res) => {
  const me = (await db.query.users.findFirst({ where: eq(users.id, req.userId) }))!;
  const rows = await db
    .select({ group: groups })
    .from(groups)
    .innerJoin(groupMembers, eq(groupMembers.groupId, groups.id))
    .where(and(eq(groupMembers.userId, req.userId), isNull(groups.deletedAt)))
    .orderBy(groups.updatedAt);
  const table = await currencyTable();

  const out = await Promise.all(
    rows.map(async ({ group }) => {
      const [ledger, members] = await Promise.all([loadGroupLedger(group.id), membersOf(group.id)]);
      const net = netBalances(ledger.expenses, ledger.settlements);
      const myBalances = moneyFor(net, req.userId);
      const lastActivity = [...ledger.expenses.map((e) => e.date), ...ledger.settlements.map((s) => s.date), group.updatedAt].reduce((a, b) => (a > b ? a : b));
      return {
        ...group,
        memberCount: members.length,
        members: members.slice(0, 5).map((m) => publicUser(m.user)),
        myBalances,
        myTotal: { currency: me.defaultCurrency, amountMinor: toTarget(myBalances, me.defaultCurrency, table) },
        lastActivityAt: lastActivity,
      };
    }),
  );
  out.sort((a, b) => b.lastActivityAt.getTime() - a.lastActivityAt.getTime());
  res.json({ groups: out });
});

// ---------- Create ----------
router.post('/', async (req, res) => {
  const body = parse(
    z.object({
      name: z.string().trim().min(1).max(80),
      type: groupTypeSchema.default('OTHER'),
      simplifyDebts: z.boolean().default(true),
      defaultCurrency: currencyCode.optional(),
      members: z.array(personRef).max(50).default([]),
    }),
    req.body,
  );
  const me = (await db.query.users.findFirst({ where: eq(users.id, req.userId) }))!;
  const currency = body.defaultCurrency ?? me.defaultCurrency;
  await assertCurrency(currency);

  const group = await db.transaction(async (tx) => {
    const [g] = await tx
      .insert(groups)
      .values({ name: body.name, type: body.type, simplifyDebts: body.simplifyDebts, defaultCurrency: currency, createdById: req.userId })
      .returning();
    await tx.insert(groupMembers).values({ groupId: g.id, userId: req.userId, role: 'ADMIN' });
    const added: string[] = [];
    for (const m of body.members) {
      if ('userId' in m && m.userId === req.userId) continue;
      const r = await addMember(g.id, req.userId, m, tx);
      if (r.added) added.push(r.person.id);
    }
    await logActivity(tx, { type: 'GROUP_CREATED', actorId: req.userId, groupId: g.id, involvedUserIds: added, data: { groupName: g.name } });
    return g;
  });
  res.status(201).json({ group });
});

// ---------- Detail ----------
router.get('/:id', async (req, res) => {
  const { group } = await assertGroupMember(req.params.id, req.userId);
  const me = (await db.query.users.findFirst({ where: eq(users.id, req.userId) }))!;
  const [ledger, members, table] = await Promise.all([loadGroupLedger(group.id), membersOf(group.id), currencyTable()]);

  const net = netBalances(ledger.expenses, ledger.settlements);
  const transfers = group.simplifyDebts ? simplifyDebts(net) : pairwiseToTransfers(pairwiseDebts(ledger.expenses, ledger.settlements));
  const spent = new Map<string, number>();
  for (const e of ledger.expenses) spent.set(e.currency, (spent.get(e.currency) ?? 0) + e.amountMinor);
  const myBalances = moneyFor(net, req.userId);
  const myShare = new Map<string, number>();
  for (const e of ledger.expenses) for (const s of e.splits) if (s.userId === req.userId) myShare.set(e.currency, (myShare.get(e.currency) ?? 0) + s.owedMinor);

  res.json({
    group,
    members: members.map((m) => ({ user: publicUser(m.user), role: m.role, joinedAt: m.joinedAt, balances: moneyFor(net, m.user.id) })),
    myBalances,
    myTotal: { currency: me.defaultCurrency, amountMinor: toTarget(myBalances, me.defaultCurrency, table) },
    transfers,
    totals: {
      spent: [...spent].map(([currency, amountMinor]) => ({ currency, amountMinor })),
      myShare: [...myShare].map(([currency, amountMinor]) => ({ currency, amountMinor })),
      expenseCount: ledger.expenses.length,
    },
  });
});

router.get('/:id/timeline', async (req, res) => {
  await assertGroupMember(req.params.id, req.userId);
  const q = parse(z.object({ limit: z.coerce.number().int().min(1).max(200).default(50), offset: z.coerce.number().int().min(0).default(0) }), req.query);
  const ledger = await loadGroupLedger(req.params.id);
  const all = buildTimeline(req.userId, ledger.expenses, ledger.settlements);
  res.json({ items: all.slice(q.offset, q.offset + q.limit), total: all.length });
});

// ---------- Update / delete ----------
router.patch('/:id', async (req, res) => {
  await assertGroupMember(req.params.id, req.userId);
  const body = parse(
    z.object({ name: z.string().trim().min(1).max(80).optional(), type: groupTypeSchema.optional(), simplifyDebts: z.boolean().optional(), defaultCurrency: currencyCode.optional() }),
    req.body,
  );
  if (body.defaultCurrency) await assertCurrency(body.defaultCurrency);
  const memberIds = await groupMemberIds(req.params.id);
  const [g] = await db.transaction(async (tx) => {
    const r = await tx.update(groups).set(body).where(eq(groups.id, req.params.id)).returning();
    await logActivity(tx, { type: 'GROUP_UPDATED', actorId: req.userId, groupId: req.params.id, involvedUserIds: memberIds, data: { groupName: r[0].name, changes: body } });
    return r;
  });
  res.json({ group: g });
});

router.delete('/:id', async (req, res) => {
  const { group, membership } = await assertGroupMember(req.params.id, req.userId);
  if (membership.role !== 'ADMIN') throw forbidden('Only group admins can delete a group');
  const memberIds = await groupMemberIds(group.id);
  await db.transaction(async (tx) => {
    await tx.update(groups).set({ deletedAt: new Date() }).where(eq(groups.id, group.id));
    await logActivity(tx, { type: 'GROUP_DELETED', actorId: req.userId, involvedUserIds: memberIds, data: { groupName: group.name } });
  });
  res.status(204).end();
});

// ---------- Members ----------
router.post('/:id/members', async (req, res) => {
  const { group } = await assertGroupMember(req.params.id, req.userId);
  const ref = parse(personRef, req.body);
  const result = await db.transaction(async (tx) => {
    const r = await addMember(group.id, req.userId, ref, tx);
    if (!r.added) throw badRequest(`${r.person.name} is already in this group`);
    const memberIds = await groupMemberIds(group.id, tx);
    await logActivity(tx, { type: 'MEMBER_ADDED', actorId: req.userId, groupId: group.id, involvedUserIds: memberIds, data: { groupName: group.name, memberName: r.person.name, memberId: r.person.id } });
    return r;
  });
  res.status(201).json({ user: publicUser(result.person) });
});

router.delete('/:id/members/:userId', async (req, res) => {
  const { group, membership } = await assertGroupMember(req.params.id, req.userId);
  const target = req.params.userId;
  if (target !== req.userId && membership.role !== 'ADMIN') throw forbidden('Only admins can remove other members');
  const ledger = await loadGroupLedger(group.id);
  const net = netBalances(ledger.expenses, ledger.settlements);
  if (moneyFor(net, target).length > 0) throw badRequest('This member still has an unsettled balance in the group');
  const memberIds = await groupMemberIds(group.id);
  const removed = await db.query.users.findFirst({ where: eq(users.id, target) });
  await db.transaction(async (tx) => {
    await tx.delete(groupMembers).where(and(eq(groupMembers.groupId, group.id), eq(groupMembers.userId, target)));
    await logActivity(tx, { type: 'MEMBER_REMOVED', actorId: req.userId, groupId: group.id, involvedUserIds: memberIds, data: { groupName: group.name, memberName: removed?.name, memberId: target } });
  });
  res.status(204).end();
});

// ---------- CSV export ----------
router.get('/:id/export.csv', async (req, res) => {
  const { group } = await assertGroupMember(req.params.id, req.userId);
  const [ledger, members, cats, table] = await Promise.all([loadGroupLedger(group.id), membersOf(group.id), db.select().from(categories), currencyTable()]);
  const memberList = members.map((m) => m.user);
  const names = new Map(memberList.map((u) => [u.id, u.name]));
  // people who left the group but appear in history
  const extra = new Set<string>();
  for (const e of ledger.expenses) for (const x of [...e.payers, ...e.splits]) if (!names.has(x.userId)) extra.add(x.userId);
  if (extra.size) for (const u of await db.select().from(users).where(inArray(users.id, [...extra]))) memberList.push(u), names.set(u.id, u.name);
  const catName = new Map(cats.map((c) => [c.id, c.name]));

  const esc = (v: unknown) => {
    const s = String(v ?? '');
    return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  const header = ['Date', 'Type', 'Description', 'Category', 'Currency', 'Amount', ...memberList.map((u) => u.name)];
  const lines = [header.map(esc).join(',')];
  const items = buildTimeline(req.userId, ledger.expenses, ledger.settlements).reverse();
  for (const it of items) {
    const dec = table.get(it.currency)?.decimals ?? 2;
    const fmt = (minor: number) => (minor / 10 ** dec).toFixed(dec);
    if (it.kind === 'expense') {
      const e = ledger.expenses.find((x) => x.id === it.id)!;
      const cols = memberList.map((u) => {
        const paid = e.payers.find((p) => p.userId === u.id)?.amountMinor ?? 0;
        const owed = e.splits.find((s) => s.userId === u.id)?.owedMinor ?? 0;
        return fmt(paid - owed);
      });
      lines.push([e.date.toISOString().slice(0, 10), 'Expense', e.description, catName.get(e.categoryId) ?? e.categoryId, e.currency, fmt(e.amountMinor), ...cols].map(esc).join(','));
    } else {
      const cols = memberList.map((u) => (u.id === it.fromUserId ? fmt(it.amountMinor) : u.id === it.toUserId ? fmt(-it.amountMinor) : '0.00'));
      lines.push(
        [it.date.toISOString().slice(0, 10), 'Payment', `${names.get(it.fromUserId)} paid ${names.get(it.toUserId)}`, 'Payment', it.currency, fmt(it.amountMinor), ...cols].map(esc).join(','),
      );
    }
  }
  const safeName = group.name.replace(/[^a-z0-9-_]+/gi, '_');
  res.setHeader('Content-Type', 'text/csv; charset=utf-8');
  res.setHeader('Content-Disposition', `attachment; filename="${safeName}_expenses.csv"`);
  res.send(lines.join('\n'));
});
