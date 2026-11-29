import cron from 'node-cron';
import { and, eq, lte } from 'drizzle-orm';
import { db } from '../db/client';
import { recurringExpenses } from '../db/schema';
import { advance, createExpense, expenseInput } from '../services/expense.service';

/** Creates every occurrence that is due (catching up if the server was off). Returns count created. */
export async function runDueRecurring(now = new Date()): Promise<number> {
  const due = await db
    .select()
    .from(recurringExpenses)
    .where(and(eq(recurringExpenses.active, true), lte(recurringExpenses.nextRunAt, now)));
  let created = 0;
  for (const r of due) {
    let next = r.nextRunAt;
    try {
      const template = expenseInput.parse(r.template);
      while (next <= now) {
        await db.transaction(async (tx) => {
          await createExpense(r.createdById, { ...template, date: next, repeat: null }, { tx, recurringId: r.id });
        });
        created++;
        next = advance(next, r.frequency);
      }
      await db.update(recurringExpenses).set({ nextRunAt: next }).where(eq(recurringExpenses.id, r.id));
    } catch (e) {
      // e.g. a member left the group – stop the series instead of failing forever
      console.warn(`Recurring ${r.id} disabled: ${(e as Error).message}`);
      await db.update(recurringExpenses).set({ active: false }).where(eq(recurringExpenses.id, r.id));
    }
  }
  return created;
}

export function startRecurringJob() {
  runDueRecurring()
    .then((n) => n && console.log(`↻ created ${n} recurring expense(s)`))
    .catch(console.error);
  // every 15 minutes
  cron.schedule('*/15 * * * *', () => {
    runDueRecurring()
      .then((n) => n && console.log(`↻ created ${n} recurring expense(s)`))
      .catch(console.error);
  });
}
