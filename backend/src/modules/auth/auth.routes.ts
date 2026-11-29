import crypto from 'node:crypto';
import { Router } from 'express';
import bcrypt from 'bcryptjs';
import { z } from 'zod';
import { and, desc, eq, gt, isNull } from 'drizzle-orm';
import { db } from '../../db/client';
import { otpCodes, users } from '../../db/schema';
import { config } from '../../config';
import { parse } from '../../lib/validate';
import { AppError, badRequest, conflict, unauthorized } from '../../lib/errors';
import { issueTokens, revokeRefreshToken, rotateRefreshToken, sha256 } from '../../lib/tokens';
import { publicUser, randomAvatarColor } from '../../lib/present';

export const router = Router();

const email = z.string().trim().toLowerCase().email();
const phone = z
  .string()
  .trim()
  .regex(/^\+?[0-9]{8,15}$/, 'Phone must be 8–15 digits, optionally starting with +');
const currency = z.string().trim().toUpperCase().length(3);

async function authResponse(user: typeof users.$inferSelect) {
  return { user: publicUser(user), ...(await issueTokens(user.id)) };
}

// ---------- Email + password ----------
router.post('/register', async (req, res) => {
  const body = parse(
    z.object({ name: z.string().trim().min(1).max(60), email, password: z.string().min(6).max(100), defaultCurrency: currency.optional() }),
    req.body,
  );
  const passwordHash = await bcrypt.hash(body.password, 10);
  const existing = await db.query.users.findFirst({ where: eq(users.email, body.email) });

  let user;
  if (existing && !existing.isGuest) throw conflict('An account with this email already exists');
  if (existing?.isGuest) {
    // Claim the guest placeholder – keeps all their group history.
    [user] = await db
      .update(users)
      .set({ name: body.name, passwordHash, isGuest: false, defaultCurrency: body.defaultCurrency ?? existing.defaultCurrency })
      .where(eq(users.id, existing.id))
      .returning();
  } else {
    [user] = await db
      .insert(users)
      .values({ name: body.name, email: body.email, passwordHash, defaultCurrency: body.defaultCurrency ?? 'INR', avatarColor: randomAvatarColor() })
      .returning();
  }
  res.status(201).json(await authResponse(user));
});

router.post('/login', async (req, res) => {
  const body = parse(z.object({ email, password: z.string().min(1) }), req.body);
  const user = await db.query.users.findFirst({ where: eq(users.email, body.email) });
  if (!user?.passwordHash || !(await bcrypt.compare(body.password, user.passwordHash))) throw unauthorized('Incorrect email or password');
  res.json(await authResponse(user));
});

// ---------- Phone OTP (mocked: code printed to the server console) ----------
router.post('/otp/request', async (req, res) => {
  const body = parse(z.object({ phone }), req.body);
  const code = String(crypto.randomInt(100000, 1000000));
  await db.insert(otpCodes).values({ phone: body.phone, codeHash: sha256(code), expiresAt: new Date(Date.now() + config.otpTtlMinutes * 60_000) });
  if (!config.isTest) console.log(`\n📱  OTP for ${body.phone}: ${code}  (valid ${config.otpTtlMinutes} min)\n`);
  const existing = await db.query.users.findFirst({ where: eq(users.phone, body.phone) });
  res.json({
    sent: true,
    isNewUser: !existing || existing.isGuest,
    expiresInSeconds: config.otpTtlMinutes * 60,
    // Returned only outside production so the app can auto-fill in local dev.
    ...(config.env !== 'production' ? { devCode: code } : {}),
  });
});

router.post('/otp/verify', async (req, res) => {
  const body = parse(
    z.object({ phone, code: z.string().trim().length(6), name: z.string().trim().min(1).max(60).optional(), defaultCurrency: currency.optional() }),
    req.body,
  );
  const otp = await db.query.otpCodes.findFirst({
    where: and(eq(otpCodes.phone, body.phone), isNull(otpCodes.consumedAt), gt(otpCodes.expiresAt, new Date())),
    orderBy: desc(otpCodes.createdAt),
  });
  if (!otp) throw badRequest('Code expired – request a new one');
  if (otp.attempts >= 5) throw new AppError(429, 'Too many attempts – request a new code', 'TOO_MANY_ATTEMPTS');
  if (otp.codeHash !== sha256(body.code)) {
    await db.update(otpCodes).set({ attempts: otp.attempts + 1 }).where(eq(otpCodes.id, otp.id));
    throw badRequest('Incorrect code');
  }

  const existing = await db.query.users.findFirst({ where: eq(users.phone, body.phone) });
  const needsProfile = !existing || existing.isGuest;
  if (needsProfile && !body.name) {
    // Don't consume the code – the app asks for a name and calls verify again.
    throw new AppError(422, 'Name required to create your account', 'NAME_REQUIRED');
  }
  await db.update(otpCodes).set({ consumedAt: new Date() }).where(eq(otpCodes.id, otp.id));

  let user = existing;
  if (!existing) {
    [user] = await db
      .insert(users)
      .values({ name: body.name!, phone: body.phone, defaultCurrency: body.defaultCurrency ?? 'INR', avatarColor: randomAvatarColor() })
      .returning();
  } else if (existing.isGuest) {
    [user] = await db.update(users).set({ name: body.name!, isGuest: false }).where(eq(users.id, existing.id)).returning();
  }
  res.json(await authResponse(user!));
});

// ---------- Tokens ----------
router.post('/refresh', async (req, res) => {
  const body = parse(z.object({ refreshToken: z.string().min(10) }), req.body);
  const { accessToken, refreshToken } = await rotateRefreshToken(body.refreshToken);
  res.json({ accessToken, refreshToken });
});

router.post('/logout', async (req, res) => {
  const body = parse(z.object({ refreshToken: z.string().min(10) }), req.body);
  await revokeRefreshToken(body.refreshToken);
  res.status(204).end();
});
