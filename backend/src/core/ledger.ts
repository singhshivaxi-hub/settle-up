/**
 * Ledger math – pure functions over expenses + settlements.
 * Everything is per-currency; amounts are integers in minor units.
 */
import { allocate } from './split';

export interface LedgerExpense {
  currency: string;
  payers: { userId: string; amountMinor: number }[];
  splits: { userId: string; owedMinor: number }[];
}

export interface LedgerSettlement {
  currency: string;
  fromUserId: string;
  toUserId: string;
  amountMinor: number;
}

export interface Transfer {
  from: string;
  to: string;
  amountMinor: number;
  currency: string;
}

/** currency → userId → net (positive = is owed money, negative = owes money) */
export type NetBalances = Map<string, Map<string, number>>;

function bump(map: Map<string, number>, key: string, by: number) {
  map.set(key, (map.get(key) ?? 0) + by);
}

function forCurrency<V>(outer: Map<string, Map<string, V>>, currency: string): Map<string, V> {
  let m = outer.get(currency);
  if (!m) outer.set(currency, (m = new Map()));
  return m;
}

/** Net position of a single expense: paid − owed, per user. */
export function expenseNet(e: LedgerExpense): Map<string, number> {
  const net = new Map<string, number>();
  for (const p of e.payers) bump(net, p.userId, p.amountMinor);
  for (const s of e.splits) bump(net, s.userId, -s.owedMinor);
  return net;
}

export function netBalances(expenses: LedgerExpense[], settlements: LedgerSettlement[]): NetBalances {
  const out: NetBalances = new Map();
  for (const e of expenses) {
    const m = forCurrency(out, e.currency);
    for (const [u, v] of expenseNet(e)) bump(m, u, v);
  }
  for (const s of settlements) {
    const m = forCurrency(out, s.currency);
    bump(m, s.fromUserId, s.amountMinor); // payer reduces their debt
    bump(m, s.toUserId, -s.amountMinor); // receiver is owed less
  }
  // drop zero entries
  for (const m of out.values()) for (const [u, v] of m) if (v === 0) m.delete(u);
  for (const [c, m] of out) if (m.size === 0) out.delete(c);
  return out;
}

/**
 * Pairwise debts (who owes whom, not simplified). Within one expense every debtor's
 * shortfall is distributed across creditors proportionally to what they are owed –
 * this is exact for the common single-payer case and integer-safe for multi-payer.
 *
 * Returns currency → "a|b" (a < b lexicographically) → amount; positive = a owes b.
 */
export function pairwiseDebts(expenses: LedgerExpense[], settlements: LedgerSettlement[]): Map<string, Map<string, number>> {
  const out = new Map<string, Map<string, number>>();
  const add = (currency: string, debtor: string, creditor: string, amt: number) => {
    if (debtor === creditor || amt === 0) return;
    const m = forCurrency(out, currency);
    if (debtor < creditor) bump(m, `${debtor}|${creditor}`, amt);
    else bump(m, `${creditor}|${debtor}`, -amt);
  };

  for (const e of expenses) {
    const net = expenseNet(e);
    const creditors = [...net].filter(([, v]) => v > 0);
    const debtors = [...net].filter(([, v]) => v < 0);
    if (creditors.length === 0) continue;
    const weights = creditors.map(([, v]) => v);
    for (const [debtor, v] of debtors) {
      const parts = allocate(-v, weights);
      creditors.forEach(([creditor], i) => add(e.currency, debtor, creditor, parts[i]));
    }
  }
  for (const s of settlements) add(s.currency, s.fromUserId, s.toUserId, -s.amountMinor);

  for (const m of out.values()) for (const [k, v] of m) if (v === 0) m.delete(k);
  for (const [c, m] of out) if (m.size === 0) out.delete(c);
  return out;
}

/** Pairwise map → list of transfers (debtor → creditor). */
export function pairwiseToTransfers(pairs: Map<string, Map<string, number>>): Transfer[] {
  const out: Transfer[] = [];
  for (const [currency, m] of pairs) {
    for (const [key, v] of m) {
      const [a, b] = key.split('|');
      if (v > 0) out.push({ from: a, to: b, amountMinor: v, currency });
      else if (v < 0) out.push({ from: b, to: a, amountMinor: -v, currency });
    }
  }
  return out.sort((x, y) => y.amountMinor - x.amountMinor);
}

/**
 * Debt simplification: greedy match of the biggest debtor with the biggest creditor.
 * Produces at most (n − 1) transfers per currency and preserves every net balance.
 */
export function simplifyDebts(balances: NetBalances): Transfer[] {
  const out: Transfer[] = [];
  for (const [currency, m] of balances) {
    const creditors = [...m].filter(([, v]) => v > 0).map(([u, v]) => ({ u, v }));
    const debtors = [...m].filter(([, v]) => v < 0).map(([u, v]) => ({ u, v: -v }));
    const byAmount = (a: { u: string; v: number }, b: { u: string; v: number }) => b.v - a.v || a.u.localeCompare(b.u);
    while (creditors.length && debtors.length) {
      creditors.sort(byAmount);
      debtors.sort(byAmount);
      const c = creditors[0];
      const d = debtors[0];
      const amt = Math.min(c.v, d.v);
      out.push({ from: d.u, to: c.u, amountMinor: amt, currency });
      c.v -= amt;
      d.v -= amt;
      if (c.v === 0) creditors.shift();
      if (d.v === 0) debtors.shift();
    }
  }
  return out;
}

/** Balance between `me` and each other user: currency → otherUserId → amount (positive = they owe me). */
export function balancesWithOthers(me: string, pairs: Map<string, Map<string, number>>): Map<string, Map<string, number>> {
  const out = new Map<string, Map<string, number>>();
  for (const [currency, m] of pairs) {
    for (const [key, v] of m) {
      const [a, b] = key.split('|');
      if (a !== me && b !== me) continue;
      const other = a === me ? b : a;
      // v > 0 means a owes b
      const theyOweMe = a === me ? -v : v;
      bump(forCurrency(out, currency), other, theyOweMe);
    }
  }
  return out;
}
