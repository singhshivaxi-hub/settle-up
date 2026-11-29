import { and, eq, inArray } from 'drizzle-orm';
import { z } from 'zod';
import { db, type DbOrTx } from '../db/client';
import { categories, currencies, expensePayers, expenseSplits, expenses, friendships, groups, recurringExpenses } from '../db/schema';
import { calculateSplits, validatePayers } from '../core/split';
import { badRequest, forbidden } from '../lib/errors';
import { logActivity } from '../lib/activity';
import { groupMemberIds, loadExpense } from './ledger.service';

export const frequencySchema = z.enum(['WEEKLY', 'MONTHLY', 'YEARLY']);

export const expenseInput = z.object({
  groupId: z.string().uuid().nullable().optional(),
  description: z.string().trim().min(1).max(120),
  amountMinor: z.number().int().positive().max(2_000_000_000),
  currency: z.string().trim().toUpperCase().length(3).default('INR'),
  categoryId: z.string().trim().default('general'),
  date: z.coerce.date().optional(),
  notes: z.string().trim().max(1000).nullable().optional(),
  splitType: z.enum(['EQUAL', 'EXACT', 'PERCENT', 'SHARES']).default('EQUAL'),
  /** Defaults to "I paid the full amount" */
  payers: z
    .array(z.object({ userId: z.string().uuid(), amountMinor: z.number().int().min(0) }))
    .min(1)
    .optional(),
  splits: z
    .array(z.object({ userId: z.string().uuid(), value: z.number().min(0).nullable().optional() }))
    .min(1),
  repeat: frequencySchema.nullable().optional(),
});
export type ExpenseInput = z.infer<typeof expenseInput>;

export function advance(date: Date, f: z.infer<typeof frequencySchema>): Date {
  const d = new Date(date);
  if (f === 'WEEKLY') d.setUTCDate(d.getUTCDate() + 7);
  if (f === 'MONTHLY') d.setUTCMonth(d.getUTCMonth() + 1);
  if (f === 'YEARLY') d.setUTCFullYear(d.getUTCFullYear() + 1);
  return d;
}

/** Validates participants and returns the user ids who should see the activity. */
async function checkParticipants(tx: DbOrTx, actorId: string, groupId: string | null, participantIds: string[]): Promise<{ audience: string[]; groupName?: string }> {
  if (groupId) {
    const g = await tx.query.groups.findFirst({ where: eq(groups.id, groupId) });
    if (!g || g.deletedAt) throw badRequest('Group not found');
    const members = await groupMemberIds(groupId, tx);
    if (!members.includes(actorId)) throw forbidden('You are not a member of this group');
    const outsiders = participantIds.filter((id) => !members.includes(id));
    if (outsiders.length) throw badRequest('Everyone in the expense must be a member of the group');
    return { audience: members, groupName: g.name };
  }
  if (!participantIds.includes(actorId)) throw badRequest('You must be part of a non-group expense');
  const others = participantIds.filter((id) => id !== actorId);
  if (others.length === 0) throw badRequest('Add at least one other person to split with');
  const rows = others.length
    ? await tx
        .select({ id: friendships.friendId })
        .from(friendships)
        .where(and(eq(friendships.userId, actorId), inArray(friendships.friendId, others)))
    : [];
  if (rows.length !== others.length) throw badRequest('You can only split non-group expenses with friends');
  return { audience: participantIds };
}

async function checkRefs(tx: DbOrTx, input: ExpenseInput) {
  const [cat, cur] = await Promise.all([
    tx.query.categories.findFirst({ where: eq(categories.id, input.categoryId) }),
    tx.query.currencies.findFirst({ where: eq(currencies.code, input.currency) }),
  ]);
  if (!cat) throw badRequest(`Unknown category ${input.categoryId}`);
  if (!cur) throw badRequest(`Unsupported currency ${input.currency}`);
}

function computeRows(actorId: string, input: ExpenseInput) {
  const payers = input.payers ?? [{ userId: actorId, amountMinor: input.amountMinor }];
  validatePayers(input.amountMinor, payers);
  const splits = calculateSplits(input.amountMinor, input.splitType, input.splits);
  const participants = [...new Set([...payers.map((p) => p.userId), ...splits.map((s) => s.userId)])];
  return { payers: payers.filter((p) => p.amountMinor > 0), splits, participants };
}

export async function createExpense(actorId: string, input: ExpenseInput, opts: { tx?: DbOrTx; recurringId?: string } = {}) {
  const run = async (tx: DbOrTx) => {
    await checkRefs(tx, input);
    const groupId = input.groupId ?? null;
    const { payers, splits, participants } = computeRows(actorId, input);
    const { audience, groupName } = await checkParticipants(tx, actorId, groupId, participants);
    const date = input.date ?? new Date();

    let recurringId = opts.recurringId ?? null;
    if (!recurringId && input.repeat) {
      const { repeat: _r, date: _d, ...template } = input;
      void _r;
      void _d;
      const [rec] = await tx
        .insert(recurringExpenses)
        .values({ groupId, createdById: actorId, frequency: input.repeat, nextRunAt: advance(date, input.repeat), template })
        .returning();
      recurringId = rec.id;
    }

    const [e] = await tx
      .insert(expenses)
      .values({
        groupId,
        description: input.description,
        categoryId: input.categoryId,
        amountMinor: input.amountMinor,
        currency: input.currency,
        date,
        notes: input.notes ?? null,
        splitType: input.splitType,
        createdById: actorId,
        recurringId,
      })
      .returning();
    if (payers.length) await tx.insert(expensePayers).values(payers.map((p) => ({ expenseId: e.id, ...p })));
    await tx.insert(expenseSplits).values(splits.map((s) => ({ expenseId: e.id, ...s })));
    await logActivity(tx, {
      type: 'EXPENSE_ADDED',
      actorId,
      groupId,
      expenseId: e.id,
      involvedUserIds: audience,
      data: { description: e.description, amountMinor: e.amountMinor, currency: e.currency, groupName, recurring: !!opts.recurringId },
    });
    return e;
  };
  return opts.tx ? run(opts.tx) : db.transaction(run);
}

export async function updateExpense(actorId: string, expenseId: string, input: ExpenseInput) {
  return db.transaction(async (tx) => {
    const before = await loadExpense(expenseId, tx);
    await checkRefs(tx, input);
    const { payers, splits, participants } = computeRows(actorId, input);
    const groupId = before.groupId; // an expense can't move between groups
    // the editor must be allowed to see the original as well
    if (!groupId) {
      const prev = new Set([...before.payers.map((p) => p.userId), ...before.splits.map((s) => s.userId)]);
      if (!prev.has(actorId)) throw forbidden();
    }
    const { audience, groupName } = await checkParticipants(tx, actorId, groupId, participants);

    const [e] = await tx
      .update(expenses)
      .set({
        description: input.description,
        categoryId: input.categoryId,
        amountMinor: input.amountMinor,
        currency: input.currency,
        date: input.date ?? before.date,
        notes: input.notes ?? null,
        splitType: input.splitType,
        updatedById: actorId,
      })
      .where(eq(expenses.id, expenseId))
      .returning();
    await tx.delete(expensePayers).where(eq(expensePayers.expenseId, expenseId));
    await tx.delete(expenseSplits).where(eq(expenseSplits.expenseId, expenseId));
    if (payers.length) await tx.insert(expensePayers).values(payers.map((p) => ({ expenseId, ...p })));
    await tx.insert(expenseSplits).values(splits.map((s) => ({ expenseId, ...s })));

    const changes: Record<string, unknown> = {};
    if (before.description !== e.description) changes.description = { from: before.description, to: e.description };
    if (before.amountMinor !== e.amountMinor) changes.amountMinor = { from: before.amountMinor, to: e.amountMinor };
    if (before.currency !== e.currency) changes.currency = { from: before.currency, to: e.currency };
    const prevPeople = new Set([...before.payers, ...before.splits].map((x) => x.userId));
    await logActivity(tx, {
      type: 'EXPENSE_UPDATED',
      actorId,
      groupId,
      expenseId,
      involvedUserIds: [...new Set([...audience, ...prevPeople])],
      data: { description: e.description, amountMinor: e.amountMinor, currency: e.currency, groupName, changes },
    });
    return e;
  });
}
