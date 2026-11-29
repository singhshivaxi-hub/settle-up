import { describe, expect, it } from 'vitest';
import { allocate, calculateSplits, validatePayers } from '../src/core/split';
import { balancesWithOthers, netBalances, pairwiseDebts, pairwiseToTransfers, simplifyDebts, type LedgerExpense } from '../src/core/ledger';
import { convertMinor } from '../src/core/fx';

const sum = (xs: number[]) => xs.reduce((a, b) => a + b, 0);

describe('allocate', () => {
  it('distributes remainders deterministically and exactly', () => {
    expect(allocate(100, [1, 1, 1])).toEqual([34, 33, 33]);
    expect(allocate(1, [1, 1, 1])).toEqual([1, 0, 0]);
    expect(allocate(1000, [2, 1, 1])).toEqual([500, 250, 250]);
  });
  it('always sums to total (property check)', () => {
    for (let t = 0; t < 500; t++) {
      const total = Math.floor(Math.random() * 1_000_000) + 1;
      const w = Array.from({ length: 1 + Math.floor(Math.random() * 9) }, () => Math.random() * 10 + 0.01);
      expect(sum(allocate(total, w))).toBe(total);
    }
  });
});

describe('calculateSplits', () => {
  const ppl = [{ userId: 'a' }, { userId: 'b' }, { userId: 'c' }];
  it('EQUAL', () => {
    const r = calculateSplits(10000, 'EQUAL', ppl);
    expect(r.map((x) => x.owedMinor)).toEqual([3334, 3333, 3333]);
  });
  it('EXACT must sum to total', () => {
    expect(() => calculateSplits(1000, 'EXACT', [{ userId: 'a', value: 400 }, { userId: 'b', value: 500 }])).toThrow(/add up/);
    const r = calculateSplits(1000, 'EXACT', [{ userId: 'a', value: 400 }, { userId: 'b', value: 600 }]);
    expect(r.map((x) => x.owedMinor)).toEqual([400, 600]);
  });
  it('PERCENT', () => {
    const r = calculateSplits(10001, 'PERCENT', [{ userId: 'a', value: 50 }, { userId: 'b', value: 25 }, { userId: 'c', value: 25 }]);
    expect(sum(r.map((x) => x.owedMinor))).toBe(10001);
    expect(() => calculateSplits(100, 'PERCENT', [{ userId: 'a', value: 50 }, { userId: 'b', value: 40 }])).toThrow(/100%/);
  });
  it('SHARES', () => {
    const r = calculateSplits(900, 'SHARES', [{ userId: 'a', value: 2 }, { userId: 'b', value: 1 }]);
    expect(r.map((x) => x.owedMinor)).toEqual([600, 300]);
  });
  it('rejects duplicates and bad amounts', () => {
    expect(() => calculateSplits(100, 'EQUAL', [{ userId: 'a' }, { userId: 'a' }])).toThrow(/Duplicate/);
    expect(() => calculateSplits(0, 'EQUAL', ppl)).toThrow(/positive/);
  });
  it('validatePayers', () => {
    expect(() => validatePayers(100, [{ userId: 'a', amountMinor: 60 }, { userId: 'b', amountMinor: 30 }])).toThrow(/add up/);
    expect(() => validatePayers(100, [{ userId: 'a', amountMinor: 60 }, { userId: 'b', amountMinor: 40 }])).not.toThrow();
  });
});

describe('ledger', () => {
  // a paid 300 for a,b,c ; b paid 90 for b,c
  const exps: LedgerExpense[] = [
    { currency: 'INR', payers: [{ userId: 'a', amountMinor: 300 }], splits: ['a', 'b', 'c'].map((u) => ({ userId: u, owedMinor: 100 })) },
    { currency: 'INR', payers: [{ userId: 'b', amountMinor: 90 }], splits: ['b', 'c'].map((u) => ({ userId: u, owedMinor: 45 })) },
  ];

  it('netBalances', () => {
    const n = netBalances(exps, []).get('INR')!;
    expect(Object.fromEntries(n)).toEqual({ a: 200, b: -55, c: -145 });
  });

  it('settlement reduces debt', () => {
    const n = netBalances(exps, [{ currency: 'INR', fromUserId: 'c', toUserId: 'a', amountMinor: 145 }]).get('INR')!;
    expect(Object.fromEntries(n)).toEqual({ a: 55, b: -55 });
  });

  it('pairwise debts', () => {
    const t = pairwiseToTransfers(pairwiseDebts(exps, []));
    expect(t).toEqual(
      expect.arrayContaining([
        { from: 'b', to: 'a', amountMinor: 100, currency: 'INR' },
        { from: 'c', to: 'a', amountMinor: 100, currency: 'INR' },
        { from: 'c', to: 'b', amountMinor: 45, currency: 'INR' },
      ]),
    );
  });

  it('simplify reduces transfers but preserves balances', () => {
    const net = netBalances(exps, []);
    const t = simplifyDebts(net);
    expect(t.length).toBe(2);
    const check = new Map<string, number>();
    for (const x of t) {
      check.set(x.from, (check.get(x.from) ?? 0) - x.amountMinor);
      check.set(x.to, (check.get(x.to) ?? 0) + x.amountMinor);
    }
    expect(Object.fromEntries(check)).toEqual(Object.fromEntries(net.get('INR')!));
  });

  it('simplify random property: balances preserved, ≤ n-1 transfers', () => {
    for (let t = 0; t < 200; t++) {
      const users = ['u1', 'u2', 'u3', 'u4', 'u5', 'u6'];
      const random: LedgerExpense[] = Array.from({ length: 10 }, () => {
        const amount = 100 + Math.floor(Math.random() * 10000);
        const payer = users[Math.floor(Math.random() * users.length)];
        const parts = allocate(amount, users.map(() => 1));
        return { currency: 'INR', payers: [{ userId: payer, amountMinor: amount }], splits: users.map((u, i) => ({ userId: u, owedMinor: parts[i] })) };
      });
      const net = netBalances(random, []);
      const tr = simplifyDebts(net);
      expect(tr.length).toBeLessThanOrEqual(Math.max(0, (net.get('INR')?.size ?? 0) - 1));
      const check = new Map<string, number>();
      for (const x of tr) {
        check.set(x.from, (check.get(x.from) ?? 0) - x.amountMinor);
        check.set(x.to, (check.get(x.to) ?? 0) + x.amountMinor);
      }
      for (const [u, v] of net.get('INR') ?? []) expect(check.get(u)).toBe(v);
    }
  });

  it('balancesWithOthers from my perspective', () => {
    const b = balancesWithOthers('a', pairwiseDebts(exps, [])).get('INR')!;
    expect(Object.fromEntries(b)).toEqual({ b: 100, c: 100 });
    const c = balancesWithOthers('c', pairwiseDebts(exps, [])).get('INR')!;
    expect(Object.fromEntries(c)).toEqual({ a: -100, b: -45 });
  });

  it('multi-payer expense stays integer-exact for debtors', () => {
    const e: LedgerExpense = {
      currency: 'USD',
      payers: [
        { userId: 'a', amountMinor: 700 },
        { userId: 'b', amountMinor: 300 },
      ],
      splits: ['a', 'b', 'c'].map((u, i) => ({ userId: u, owedMinor: [334, 333, 333][i] })),
    };
    const t = pairwiseToTransfers(pairwiseDebts([e], []));
    expect(sum(t.filter((x) => x.from === 'c').map((x) => x.amountMinor))).toBe(333);
  });
});

describe('fx', () => {
  it('converts across decimals', () => {
    const usd = { code: 'USD', decimals: 2, usdRate: 1 };
    const inr = { code: 'INR', decimals: 2, usdRate: 84 };
    const jpy = { code: 'JPY', decimals: 0, usdRate: 150 };
    expect(convertMinor(100, usd, inr)).toBe(8400);
    expect(convertMinor(100, usd, jpy)).toBe(150);
    expect(convertMinor(8400, inr, usd)).toBe(100);
  });
});
