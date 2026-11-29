import { Router } from 'express';
import { z } from 'zod';
import { and, eq, isNull } from 'drizzle-orm';
import { db } from '../../db/client';
import { currencies, groups, settlements, users } from '../../db/schema';
import { parse } from '../../lib/validate';
import { badRequest, forbidden, notFound } from '../../lib/errors';
import { publicUser } from '../../lib/present';
import { logActivity } from '../../lib/activity';
import { assertGroupMember, groupMemberIds } from '../../services/ledger.service';
import { ensureFriendship } from '../../services/people.service';

export const router = Router();

const input = z.object({
  groupId: z.string().uuid().nullable().optional(),
  fromUserId: z.string().uuid(),
  toUserId: z.string().uuid(),
  amountMinor: z.number().int().positive(),
  currency: z.string().trim().toUpperCase().length(3),
  date: z.coerce.date().optional(),
  method: z.enum(['cash', 'upi', 'bank', 'card', 'other']).default('cash'),
  note: z.string().trim().max(500).nullable().optional(),
});

async function loadSettlement(id: string, userId: string) {
  const s = await db.query.settlements.findFirst({ where: and(eq(settlements.id, id), isNull(settlements.deletedAt)) });
  if (!s) throw notFound('Payment');
  if (s.groupId) await assertGroupMember(s.groupId, userId);
  else if (![s.fromUserId, s.toUserId, s.createdById].includes(userId)) throw forbidden();
  return s;
}

router.post('/', async (req, res) => {
  const body = parse(input, req.body);
  if (body.fromUserId === body.toUserId) throw badRequest('Payer and receiver must be different people');
  if (!(await db.query.currencies.findFirst({ where: eq(currencies.code, body.currency) }))) throw badRequest(`Unsupported currency ${body.currency}`);

  let audience: string[];
  let groupName: string | undefined;
  if (body.groupId) {
    const { group } = await assertGroupMember(body.groupId, req.userId);
    const members = await groupMemberIds(body.groupId);
    if (!members.includes(body.fromUserId) || !members.includes(body.toUserId)) throw badRequest('Both people must be members of the group');
    audience = members;
    groupName = group.name;
  } else {
    if (![body.fromUserId, body.toUserId].includes(req.userId)) throw badRequest('You must be the payer or the receiver');
    audience = [body.fromUserId, body.toUserId];
  }
  const people = await db.select().from(users).where(eq(users.id, body.fromUserId));
  const to = await db.query.users.findFirst({ where: eq(users.id, body.toUserId) });
  if (!people[0] || !to) throw notFound('User');

  const s = await db.transaction(async (tx) => {
    const [row] = await tx
      .insert(settlements)
      .values({ ...body, groupId: body.groupId ?? null, note: body.note ?? null, date: body.date ?? new Date(), createdById: req.userId })
      .returning();
    await ensureFriendship(body.fromUserId, body.toUserId, tx);
    await logActivity(tx, {
      type: 'SETTLEMENT_ADDED',
      actorId: req.userId,
      groupId: row.groupId,
      settlementId: row.id,
      involvedUserIds: audience,
      data: { fromName: people[0].name, toName: to.name, fromUserId: row.fromUserId, toUserId: row.toUserId, amountMinor: row.amountMinor, currency: row.currency, groupName },
    });
    return row;
  });
  res.status(201).json({ settlement: { ...s, fromUser: publicUser(people[0]), toUser: publicUser(to) } });
});

router.get('/:id', async (req, res) => {
  const s = await loadSettlement(req.params.id, req.userId);
  const [from, to, group] = await Promise.all([
    db.query.users.findFirst({ where: eq(users.id, s.fromUserId) }),
    db.query.users.findFirst({ where: eq(users.id, s.toUserId) }),
    s.groupId ? db.query.groups.findFirst({ where: eq(groups.id, s.groupId) }) : null,
  ]);
  res.json({ settlement: { ...s, fromUser: publicUser(from!), toUser: publicUser(to!), group: group ? { id: group.id, name: group.name } : null } });
});

router.delete('/:id', async (req, res) => {
  const s = await loadSettlement(req.params.id, req.userId);
  const audience = s.groupId ? await groupMemberIds(s.groupId) : [s.fromUserId, s.toUserId];
  await db.transaction(async (tx) => {
    await tx.update(settlements).set({ deletedAt: new Date() }).where(eq(settlements.id, s.id));
    await logActivity(tx, {
      type: 'SETTLEMENT_DELETED',
      actorId: req.userId,
      groupId: s.groupId,
      settlementId: s.id,
      involvedUserIds: audience,
      data: { amountMinor: s.amountMinor, currency: s.currency, fromUserId: s.fromUserId, toUserId: s.toUserId },
    });
  });
  res.status(204).end();
});
