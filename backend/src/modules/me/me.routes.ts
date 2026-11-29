import { Router } from 'express';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { eq } from 'drizzle-orm';
import { db } from '../../db/client';
import { currencies, users } from '../../db/schema';
import { parse } from '../../lib/validate';
import { badRequest, notFound, unauthorized } from '../../lib/errors';
import { publicUser } from '../../lib/present';

export const router = Router();

router.get('/', async (req, res) => {
  const u = await db.query.users.findFirst({ where: eq(users.id, req.userId) });
  if (!u) throw notFound('User');
  res.json({ user: publicUser(u), hasPassword: !!u.passwordHash });
});

router.patch('/', async (req, res) => {
  const body = parse(
    z.object({
      name: z.string().trim().min(1).max(60).optional(),
      email: z.string().trim().toLowerCase().email().nullable().optional(),
      phone: z
        .string()
        .trim()
        .regex(/^\+?[0-9]{8,15}$/)
        .nullable()
        .optional(),
      defaultCurrency: z.string().trim().toUpperCase().length(3).optional(),
      avatarColor: z
        .string()
        .regex(/^#[0-9A-Fa-f]{6}$/)
        .optional(),
    }),
    req.body,
  );
  if (body.defaultCurrency) {
    const c = await db.query.currencies.findFirst({ where: eq(currencies.code, body.defaultCurrency) });
    if (!c) throw badRequest(`Unsupported currency ${body.defaultCurrency}`);
  }
  const [u] = await db.update(users).set(body).where(eq(users.id, req.userId)).returning();
  res.json({ user: publicUser(u) });
});

router.post('/password', async (req, res) => {
  const body = parse(z.object({ currentPassword: z.string().optional(), newPassword: z.string().min(6).max(100) }), req.body);
  const u = await db.query.users.findFirst({ where: eq(users.id, req.userId) });
  if (!u) throw notFound('User');
  if (u.passwordHash && !(body.currentPassword && (await bcrypt.compare(body.currentPassword, u.passwordHash)))) {
    throw unauthorized('Current password is incorrect');
  }
  await db
    .update(users)
    .set({ passwordHash: await bcrypt.hash(body.newPassword, 10) })
    .where(eq(users.id, req.userId));
  res.status(204).end();
});
