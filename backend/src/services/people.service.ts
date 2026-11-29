import { eq } from 'drizzle-orm';
import { z } from 'zod';
import { db, type DbOrTx } from '../db/client';
import { friendships, users } from '../db/schema';
import { badRequest, notFound } from '../lib/errors';
import { randomAvatarColor } from '../lib/present';

/** A person reference: an existing user id, or contact details (creates a guest if unknown). */
export const personRef = z.union([
  z.object({ userId: z.string().uuid() }),
  z.object({
    name: z.string().trim().min(1).max(60).optional(),
    email: z.string().trim().toLowerCase().email().optional(),
    phone: z
      .string()
      .trim()
      .regex(/^\+?[0-9]{8,15}$/)
      .optional(),
  }),
]);
export type PersonRef = z.infer<typeof personRef>;

export async function resolvePerson(ref: PersonRef, actorId: string, tx: DbOrTx = db) {
  if ('userId' in ref) {
    const u = await tx.query.users.findFirst({ where: eq(users.id, ref.userId) });
    if (!u) throw notFound('User');
    return u;
  }
  if (ref.email) {
    const u = await tx.query.users.findFirst({ where: eq(users.email, ref.email) });
    if (u) return u;
  }
  if (ref.phone) {
    const u = await tx.query.users.findFirst({ where: eq(users.phone, ref.phone) });
    if (u) return u;
  }
  if (!ref.name) throw badRequest('No user found – provide a name to add them as a guest');
  const [guest] = await tx
    .insert(users)
    .values({ name: ref.name, email: ref.email ?? null, phone: ref.phone ?? null, isGuest: true, createdById: actorId, avatarColor: randomAvatarColor() })
    .returning();
  return guest;
}

export async function ensureFriendship(a: string, b: string, tx: DbOrTx = db): Promise<boolean> {
  if (a === b) return false;
  const inserted = await tx
    .insert(friendships)
    .values([
      { userId: a, friendId: b },
      { userId: b, friendId: a },
    ])
    .onConflictDoNothing()
    .returning();
  return inserted.length > 0;
}
