import type { DbOrTx } from '../db/client';
import { activities, activityType } from '../db/schema';

export type ActivityType = (typeof activityType.enumValues)[number];

export async function logActivity(
  tx: DbOrTx,
  a: {
    type: ActivityType;
    actorId: string;
    involvedUserIds: string[];
    groupId?: string | null;
    expenseId?: string | null;
    settlementId?: string | null;
    data?: Record<string, unknown>;
  },
) {
  await tx.insert(activities).values({
    type: a.type,
    actorId: a.actorId,
    groupId: a.groupId ?? null,
    expenseId: a.expenseId ?? null,
    settlementId: a.settlementId ?? null,
    involvedUserIds: [...new Set([a.actorId, ...a.involvedUserIds])],
    data: a.data ?? {},
  });
}
