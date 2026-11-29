import { Router } from 'express';
import { z } from 'zod';
import { and, desc, eq, lt, sql } from 'drizzle-orm';
import { db } from '../../db/client';
import { activities, users } from '../../db/schema';
import { parse } from '../../lib/validate';
import { publicUser } from '../../lib/present';

export const router = Router();

router.get('/', async (req, res) => {
  const q = parse(
    z.object({
      limit: z.coerce.number().int().min(1).max(100).default(30),
      before: z.coerce.date().optional(),
      groupId: z.string().uuid().optional(),
    }),
    req.query,
  );
  const rows = await db
    .select({ a: activities, actor: users })
    .from(activities)
    .innerJoin(users, eq(users.id, activities.actorId))
    .where(
      and(
        sql`${req.userId}::uuid = ANY(${activities.involvedUserIds})`,
        q.before ? lt(activities.createdAt, q.before) : undefined,
        q.groupId ? eq(activities.groupId, q.groupId) : undefined,
      ),
    )
    .orderBy(desc(activities.createdAt))
    .limit(q.limit + 1);

  const hasMore = rows.length > q.limit;
  const items = rows.slice(0, q.limit).map(({ a, actor }) => ({
    id: a.id,
    type: a.type,
    actor: publicUser(actor),
    isMine: a.actorId === req.userId,
    groupId: a.groupId,
    expenseId: a.expenseId,
    settlementId: a.settlementId,
    data: a.data,
    createdAt: a.createdAt,
  }));
  res.json({ items, nextBefore: hasMore ? items[items.length - 1].createdAt : null });
});
