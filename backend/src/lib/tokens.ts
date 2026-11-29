import crypto from 'node:crypto';
import jwt, { type SignOptions } from 'jsonwebtoken';
import { and, eq, isNull, gt } from 'drizzle-orm';
import { config } from '../config';
import { db } from '../db/client';
import { refreshTokens } from '../db/schema';
import { unauthorized } from './errors';

export const sha256 = (s: string) => crypto.createHash('sha256').update(s).digest('hex');

export function signAccessToken(userId: string): string {
  return jwt.sign({ sub: userId }, config.jwt.accessSecret, { expiresIn: config.jwt.accessTtl as SignOptions['expiresIn'] });
}

export function verifyAccessToken(token: string): string {
  try {
    const payload = jwt.verify(token, config.jwt.accessSecret) as jwt.JwtPayload;
    if (!payload.sub) throw new Error('no sub');
    return payload.sub;
  } catch {
    throw unauthorized('Invalid or expired access token');
  }
}

export async function issueTokens(userId: string) {
  const refreshToken = crypto.randomBytes(48).toString('hex');
  await db.insert(refreshTokens).values({
    userId,
    tokenHash: sha256(refreshToken),
    expiresAt: new Date(Date.now() + config.jwt.refreshTtlDays * 86_400_000),
  });
  return { accessToken: signAccessToken(userId), refreshToken };
}

/** Rotates a refresh token: the old one is revoked, a new pair is returned. */
export async function rotateRefreshToken(token: string) {
  const [row] = await db
    .update(refreshTokens)
    .set({ revokedAt: new Date() })
    .where(and(eq(refreshTokens.tokenHash, sha256(token)), isNull(refreshTokens.revokedAt), gt(refreshTokens.expiresAt, new Date())))
    .returning();
  if (!row) throw unauthorized('Invalid or expired refresh token');
  return { userId: row.userId, ...(await issueTokens(row.userId)) };
}

export async function revokeRefreshToken(token: string) {
  await db.update(refreshTokens).set({ revokedAt: new Date() }).where(eq(refreshTokens.tokenHash, sha256(token)));
}
