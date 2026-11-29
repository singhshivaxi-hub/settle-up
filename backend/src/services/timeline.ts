import type { FullExpense, FullSettlement } from './ledger.service';

export type TimelineItem =
  | {
      kind: 'expense';
      id: string;
      date: Date;
      groupId: string | null;
      description: string;
      categoryId: string;
      amountMinor: number;
      currency: string;
      splitType: string;
      hasReceipt: boolean;
      payers: { userId: string; amountMinor: number }[];
      /** From the viewer's perspective: positive = viewer lent, negative = viewer borrowed */
      myNetMinor: number;
      involved: boolean;
    }
  | {
      kind: 'settlement';
      id: string;
      date: Date;
      groupId: string | null;
      fromUserId: string;
      toUserId: string;
      amountMinor: number;
      currency: string;
      method: string | null;
      note: string | null;
    };

export function buildTimeline(viewerId: string, expenses: FullExpense[], settlements: FullSettlement[]): TimelineItem[] {
  const items: TimelineItem[] = [
    ...expenses.map((e) => {
      const paid = e.payers.filter((p) => p.userId === viewerId).reduce((a, p) => a + p.amountMinor, 0);
      const owed = e.splits.filter((s) => s.userId === viewerId).reduce((a, s) => a + s.owedMinor, 0);
      return {
        kind: 'expense' as const,
        id: e.id,
        date: e.date,
        groupId: e.groupId,
        description: e.description,
        categoryId: e.categoryId,
        amountMinor: e.amountMinor,
        currency: e.currency,
        splitType: e.splitType,
        hasReceipt: !!e.receiptPath,
        payers: e.payers,
        myNetMinor: paid - owed,
        involved: paid > 0 || owed > 0,
      };
    }),
    ...settlements.map((s) => ({
      kind: 'settlement' as const,
      id: s.id,
      date: s.date,
      groupId: s.groupId,
      fromUserId: s.fromUserId,
      toUserId: s.toUserId,
      amountMinor: s.amountMinor,
      currency: s.currency,
      method: s.method,
      note: s.note,
    })),
  ];
  return items.sort((a, b) => b.date.getTime() - a.date.getTime());
}
