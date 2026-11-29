import { Router } from 'express';
import { and, eq, inArray, isNull } from 'drizzle-orm';
import { db } from '../../db/client';
import { friendships, groupMembers, groups, users } from '../../db/schema';
import { balancesWithOthers, pairwiseDebts } from '../../core/ledger';
import { parse } from '../../lib/validate';
import { badRequest, conflict, notFound } from '../../lib/errors';
import { publicUser } from '../../lib/present';
import { logActivity } from '../../lib/activity';
import { currencyTable, loadUserLedger, toTarget, usersByIds } from '../../services/ledger.service';
import { ensureFriendship, personRef, resolvePerson } from '../../services/people.service';
import { buildTimeline } from '../../services/timeline';

export const router = Router();

type Money = { currency: string; amountMinor: number };

/** Balances between the viewer and every counterparty, across all groups + non-group. */
async function myCounterpartyBalances(userId: string) {
  const ledger = await loadUserLedger(userId);
  const byCurrency = balancesWithOthers(userId, pairwiseDebts(ledger.expenses, ledger.settlements));
  const perUser = new Map<string, Money[]>();
  for (const [currency, m] of byCurrency) {
    for (const [other, amt] of m) {
      if (amt === 0) continue;
      if (!perUser.has(other)) perUser.set(other, []);
      perUser.get(other)!.push({ currency, amountMinor: amt });
    }
  }
  return { perUser, ledger };
}

router.get('/', async (req, res) => {
  const me = (await db.query.users.findFirst({ where: eq(users.id, req.userId) }))!;
  const [friendRows, { perUser }, table] = await Promise.all([
    db.select({ friendId: friendships.friendId }).from(friendships).where(eq(friendships.userId, req.userId)),
    myCounterpartyBalances(req.userId),
    currencyTable(),
  ]);
  const ids = new Set([...friendRows.map((f) => f.friendId), ...perUser.keys()]);
  const people = await usersByIds([...ids]);

  let owedToYou = 0;
  let youOwe = 0;
  const friends = [...ids]
    .filter((id) => people.has(id))
    .map((id) => {
      const balances = perUser.get(id) ?? [];
      const total = toTarget(balances, me.defaultCurrency, table);
      if (total > 0) owedToYou += total;
      else youOwe += -total;
      return { user: publicUser(people.get(id)!), balances, total: { currency: me.defaultCurrency, amountMinor: total } };
    })
    .sort((a, b) => Math.abs(b.total.amountMinor) - Math.abs(a.total.amountMinor) || a.user.name.localeCompare(b.user.name));

  res.json({
    summary: { currency: me.defaultCurrency, owedToYouMinor: owedToYou, youOweMinor: youOwe, netMinor: owedToYou - youOwe },
    friends,
  });
});

router.post('/', async (req, res) => {
  const ref = parse(personRef, req.body);
  if ('userId' in ref && ref.userId === req.userId) throw badRequest("You can't add yourself");
  const friend = await db.transaction(async (tx) => {
    const f = await resolvePerson(ref, req.userId, tx);
    if (f.id === req.userId) throw badRequest("You can't add yourself");
    const created = await ensureFriendship(req.userId, f.id, tx);
    if (!created) throw conflict(`${f.name} is already your friend`);
    await logActivity(tx, { type: 'FRIEND_ADDED', actorId: req.userId, involvedUserIds: [f.id], data: { friendName: f.name } });
    return f;
  });
  res.status(201).json({ user: publicUser(friend) });
});

router.get('/:id', async (req, res) => {
  const friendId = req.params.id;
  const me = (await db.query.users.findFirst({ where: eq(users.id, req.userId) }))!;
  const friend = await db.query.users.findFirst({ where: eq(users.id, friendId) });
  if (!friend) throw notFound('Friend');

  const [{ perUser, ledger }, table] = await Promise.all([myCounterpartyBalances(req.userId), currencyTable()]);
  const balances = perUser.get(friendId) ?? [];

  // Shared expenses/settlements: both of us take part.
  const involves = (ids: string[]) => ids.includes(friendId);
  const sharedExpenses = ledger.expenses.filter((e) => involves([...e.payers.map((p) => p.userId), ...e.splits.map((s) => s.userId)]));
  const sharedSettlements = ledger.settlements.filter((s) => s.fromUserId === friendId || s.toUserId === friendId);

  // Per-group breakdown (Splitwise shows "in Goa Trip you owe …")
  const commonGroupRows = await db
    .select({ id: groups.id, name: groups.name, type: groups.type })
    .from(groups)
    .innerJoin(groupMembers, eq(groupMembers.groupId, groups.id))
    .where(and(isNull(groups.deletedAt), eq(groupMembers.userId, req.userId)));
  const commonIds = commonGroupRows.map((g) => g.id);
  const friendGroups = new Set(
    commonIds.length === 0
      ? []
      : (
          await db
            .select({ g: groupMembers.groupId })
            .from(groupMembers)
            .where(and(eq(groupMembers.userId, friendId), inArray(groupMembers.groupId, commonIds)))
        ).map((r) => r.g),
  );
  const sharedGroups = commonGroupRows
    .filter((g) => friendGroups.has(g.id))
    .map((g) => {
      const pw = pairwiseDebts(
        sharedExpenses.filter((e) => e.groupId === g.id),
        sharedSettlements.filter((s) => s.groupId === g.id),
      );
      const b = balancesWithOthers(req.userId, pw);
      const gb: Money[] = [];
      for (const [currency, m] of b) if (m.get(friendId)) gb.push({ currency, amountMinor: m.get(friendId)! });
      return { ...g, balances: gb };
    });
  const nonGroup = balancesWithOthers(
    req.userId,
    pairwiseDebts(
      sharedExpenses.filter((e) => !e.groupId),
      sharedSettlements.filter((s) => !s.groupId),
    ),
  );
  const nonGroupBalances: Money[] = [];
  for (const [currency, m] of nonGroup) if (m.get(friendId)) nonGroupBalances.push({ currency, amountMinor: m.get(friendId)! });

  const isFriend = !!(await db.query.friendships.findFirst({ where: and(eq(friendships.userId, req.userId), eq(friendships.friendId, friendId)) }));
  const groupNames = new Map(commonGroupRows.map((g) => [g.id, g.name]));
  const peopleIds = new Set<string>();
  for (const e of sharedExpenses) for (const x of [...e.payers, ...e.splits]) peopleIds.add(x.userId);
  for (const s of sharedSettlements) peopleIds.add(s.fromUserId), peopleIds.add(s.toUserId);
  const people = await usersByIds([...peopleIds]);
  res.json({
    people: Object.fromEntries([...people].map(([id, u]) => [id, publicUser(u)])),
    user: publicUser(friend),
    isFriend,
    balances,
    total: { currency: me.defaultCurrency, amountMinor: toTarget(balances, me.defaultCurrency, table) },
    sharedGroups,
    nonGroupBalances,
    items: buildTimeline(req.userId, sharedExpenses, sharedSettlements).map((i) => ({ ...i, groupName: i.groupId ? (groupNames.get(i.groupId) ?? null) : null })),
  });
});

router.delete('/:id', async (req, res) => {
  const { perUser } = await myCounterpartyBalances(req.userId);
  if ((perUser.get(req.params.id) ?? []).some((b) => b.amountMinor !== 0)) throw badRequest('Settle up all balances before removing this friend');
  await db
    .delete(friendships)
    .where(and(inArray(friendships.userId, [req.userId, req.params.id]), inArray(friendships.friendId, [req.userId, req.params.id])));
  res.status(204).end();
});

