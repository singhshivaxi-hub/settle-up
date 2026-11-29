/** Loads ledgers from the DB and applies the pure math in core/ledger.ts. */
import { and, eq, inArray, isNull, or, sql } from 'drizzle-orm';
import { db, type DbOrTx } from '../db/client';
import { currencies, expensePayers, expenseSplits, expenses, groupMembers, groups, settlements, users } from '../db/schema';
import type { LedgerExpense, LedgerSettlement } from '../core/ledger';
import { convertMinor, type CurrencyInfo } from '../core/fx';
import { forbidden, notFound } from '../lib/errors';

export interface FullExpense extends LedgerExpense {
  id: string;
  groupId: string | null;
  description: string;
  categoryId: string;
  amountMinor: number;
  date: Date;
  createdById: string;
  receiptPath: string | null;
  splitType: string;
}

export interface FullSettlement extends LedgerSettlement {
  id: string;
  groupId: string | null;
  date: Date;
  method: string | null;
  note: string | null;
}

async function hydrateExpenses(rows: (typeof expenses.$inferSelect)[], tx: DbOrTx = db): Promise<FullExpense[]> {
  if (rows.length === 0) return [];
  const ids = rows.map((r) => r.id);
  const [payers, splits] = await Promise.all([
    tx.select().from(expensePayers).where(inArray(expensePayers.expenseId, ids)),
    tx.select().from(expenseSplits).where(inArray(expenseSplits.expenseId, ids)),
  ]);
  return rows.map((e) => ({
    id: e.id,
    groupId: e.groupId,
    description: e.description,
    categoryId: e.categoryId,
    amountMinor: e.amountMinor,
    currency: e.currency,
    date: e.date,
    createdById: e.createdById,
    receiptPath: e.receiptPath,
    splitType: e.splitType,
    payers: payers.filter((p) => p.expenseId === e.id).map((p) => ({ userId: p.userId, amountMinor: p.amountMinor })),
    splits: splits.filter((s) => s.expenseId === e.id).map((s) => ({ userId: s.userId, owedMinor: s.owedMinor })),
  }));
}

const settlementRow = (s: typeof settlements.$inferSelect): FullSettlement => ({
  id: s.id,
  groupId: s.groupId,
  currency: s.currency,
  fromUserId: s.fromUserId,
  toUserId: s.toUserId,
  amountMinor: s.amountMinor,
  date: s.date,
  method: s.method,
  note: s.note,
});

export async function loadGroupLedger(groupId: string, tx: DbOrTx = db) {
  const [expRows, setRows] = await Promise.all([
    tx.select().from(expenses).where(and(eq(expenses.groupId, groupId), isNull(expenses.deletedAt))),
    tx.select().from(settlements).where(and(eq(settlements.groupId, groupId), isNull(settlements.deletedAt))),
  ]);
  return { expenses: await hydrateExpenses(expRows, tx), settlements: setRows.map(settlementRow) };
}

/** Every live expense/settlement the user takes part in (across groups and non-group). */
export async function loadUserLedger(userId: string) {
  const involved = sql`(
    ${expenses.id} IN (SELECT expense_id FROM expense_payers WHERE user_id = ${userId})
    OR ${expenses.id} IN (SELECT expense_id FROM expense_splits WHERE user_id = ${userId})
  )`;
  const liveGroup = sql`(${expenses.groupId} IS NULL OR ${expenses.groupId} IN (SELECT id FROM groups WHERE deleted_at IS NULL))`;
  const expRows = await db.select().from(expenses).where(and(isNull(expenses.deletedAt), involved, liveGroup));
  const setRows = await db
    .select()
    .from(settlements)
    .where(
      and(
        isNull(settlements.deletedAt),
        or(eq(settlements.fromUserId, userId), eq(settlements.toUserId, userId)),
        sql`(${settlements.groupId} IS NULL OR ${settlements.groupId} IN (SELECT id FROM groups WHERE deleted_at IS NULL))`,
      ),
    );
  return { expenses: await hydrateExpenses(expRows), settlements: setRows.map(settlementRow) };
}

export async function loadExpense(id: string, tx: DbOrTx = db) {
  const row = await tx.query.expenses.findFirst({ where: and(eq(expenses.id, id), isNull(expenses.deletedAt)) });
  if (!row) throw notFound('Expense');
  return (await hydrateExpenses([row], tx))[0];
}

// ---------- Access control ----------
export async function getGroupOrThrow(groupId: string) {
  const g = await db.query.groups.findFirst({ where: and(eq(groups.id, groupId), isNull(groups.deletedAt)) });
  if (!g) throw notFound('Group');
  return g;
}

export async function groupMemberIds(groupId: string, tx: DbOrTx = db): Promise<string[]> {
  const rows = await tx.select({ userId: groupMembers.userId }).from(groupMembers).where(eq(groupMembers.groupId, groupId));
  return rows.map((r) => r.userId);
}

export async function assertGroupMember(groupId: string, userId: string) {
  const g = await getGroupOrThrow(groupId);
  const m = await db.query.groupMembers.findFirst({ where: and(eq(groupMembers.groupId, groupId), eq(groupMembers.userId, userId)) });
  if (!m) throw forbidden('You are not a member of this group');
  return { group: g, membership: m };
}

/** Users can see an expense if they're in its group, or (non-group) a participant. */
export async function assertCanAccessExpense(e: FullExpense, userId: string) {
  if (e.groupId) {
    await assertGroupMember(e.groupId, userId);
    return;
  }
  const participants = new Set([...e.payers.map((p) => p.userId), ...e.splits.map((s) => s.userId), e.createdById]);
  if (!participants.has(userId)) throw forbidden();
}

// ---------- Currency helpers ----------
export async function currencyTable(): Promise<Map<string, CurrencyInfo>> {
  const rows = await db.select().from(currencies);
  return new Map(rows.map((r) => [r.code, { code: r.code, decimals: r.decimals, usdRate: r.usdRate }]));
}

/** Converts {currency → amount} into a single target-currency total (display only). */
export function toTarget(amounts: { currency: string; amountMinor: number }[], target: string, table: Map<string, CurrencyInfo>): number {
  const t = table.get(target);
  if (!t) return 0;
  return amounts.reduce((sum, a) => {
    const from = table.get(a.currency);
    return from ? sum + convertMinor(a.amountMinor, from, t) : sum;
  }, 0);
}

export async function usersByIds(ids: string[]) {
  if (ids.length === 0) return new Map<string, typeof users.$inferSelect>();
  const rows = await db.select().from(users).where(inArray(users.id, [...new Set(ids)]));
  return new Map(rows.map((u) => [u.id, u]));
}
