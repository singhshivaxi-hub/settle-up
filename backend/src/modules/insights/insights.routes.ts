import { Router } from 'express';
import { z } from 'zod';
import { eq } from 'drizzle-orm';
import { db } from '../../db/client';
import { categories, users } from '../../db/schema';
import { convertMinor } from '../../core/fx';
import { parse } from '../../lib/validate';
import { assertGroupMember, currencyTable, loadGroupLedger, loadUserLedger } from '../../services/ledger.service';

export const router = Router();

/**
 * "My share" spending insights: what the user actually consumed (their split),
 * converted into a single display currency. Optional group filter.
 */
router.get('/', async (req, res) => {
  const q = parse(
    z.object({
      months: z.coerce.number().int().min(1).max(24).default(6),
      groupId: z.string().uuid().optional(),
      currency: z.string().trim().toUpperCase().length(3).optional(),
    }),
    req.query,
  );
  const me = (await db.query.users.findFirst({ where: eq(users.id, req.userId) }))!;
  const target = q.currency ?? me.defaultCurrency;
  if (q.groupId) await assertGroupMember(q.groupId, req.userId);
  const [ledger, table, cats] = await Promise.all([q.groupId ? loadGroupLedger(q.groupId) : loadUserLedger(req.userId), currencyTable(), db.select().from(categories)]);
  const t = table.get(target) ?? table.get('INR')!;

  const now = new Date();
  const start = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - (q.months - 1), 1));
  const monthKeys: string[] = [];
  for (let i = 0; i < q.months; i++) {
    const d = new Date(Date.UTC(start.getUTCFullYear(), start.getUTCMonth() + i, 1));
    monthKeys.push(d.toISOString().slice(0, 7));
  }
  const byMonth = new Map(monthKeys.map((k) => [k, 0]));
  const byCategory = new Map<string, number>();
  let myShare = 0;
  let iPaid = 0;
  let groupSpend = 0;

  for (const e of ledger.expenses) {
    if (e.date < start) continue;
    const from = table.get(e.currency);
    if (!from) continue;
    const share = e.splits.find((s) => s.userId === req.userId)?.owedMinor ?? 0;
    const paid = e.payers.find((p) => p.userId === req.userId)?.amountMinor ?? 0;
    const shareT = convertMinor(share, from, t);
    myShare += shareT;
    iPaid += convertMinor(paid, from, t);
    groupSpend += convertMinor(e.amountMinor, from, t);
    const mk = e.date.toISOString().slice(0, 7);
    if (byMonth.has(mk)) byMonth.set(mk, byMonth.get(mk)! + shareT);
    if (shareT > 0) byCategory.set(e.categoryId, (byCategory.get(e.categoryId) ?? 0) + shareT);
  }
  const catInfo = new Map(cats.map((c) => [c.id, c]));
  res.json({
    currency: t.code,
    from: start,
    totals: { myShareMinor: myShare, iPaidMinor: iPaid, totalSpendMinor: groupSpend },
    byMonth: [...byMonth].map(([month, amountMinor]) => ({ month, amountMinor })),
    byCategory: [...byCategory]
      .map(([categoryId, amountMinor]) => ({ category: catInfo.get(categoryId), amountMinor }))
      .sort((a, b) => b.amountMinor - a.amountMinor),
  });
});
