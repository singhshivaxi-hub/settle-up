import { Router } from 'express';
import { z } from 'zod';
import { asc, eq } from 'drizzle-orm';
import { db } from '../../db/client';
import { categories, currencies } from '../../db/schema';
import { parse } from '../../lib/validate';
import { notFound } from '../../lib/errors';

export const router = Router();

router.get('/categories', async (_req, res) => {
  res.json({ categories: await db.select().from(categories).orderBy(asc(categories.sortOrder)) });
});

router.get('/currencies', async (_req, res) => {
  res.json({ currencies: await db.select().from(currencies).orderBy(asc(currencies.code)) });
});

/** Manual FX rate editing (no external rate API in local mode). */
router.patch('/currencies/:code', async (req, res) => {
  const body = parse(z.object({ usdRate: z.number().positive() }), req.body);
  const [c] = await db
    .update(currencies)
    .set({ usdRate: body.usdRate })
    .where(eq(currencies.code, req.params.code.toUpperCase()))
    .returning();
  if (!c) throw notFound('Currency');
  res.json({ currency: c });
});
