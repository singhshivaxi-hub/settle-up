/**
 * Split calculator – pure, integer-only money math.
 * Guarantees: every split sums EXACTLY to the expense amount (no lost/extra paise).
 */
import { AppError } from '../lib/errors';

export type SplitType = 'EQUAL' | 'EXACT' | 'PERCENT' | 'SHARES';

export interface SplitInput {
  userId: string;
  /** EXACT: minor units · PERCENT: 0–100 · SHARES: weight > 0 · EQUAL: ignored */
  value?: number | null;
}

export interface SplitResult {
  userId: string;
  owedMinor: number;
  shareValue: number | null;
}

/**
 * Largest-remainder allocation: splits `total` into integer parts proportional to
 * `weights`. Leftover units go to the largest fractional remainders, ties broken by
 * input order (deterministic).
 */
export function allocate(total: number, weights: number[]): number[] {
  if (!Number.isInteger(total)) throw new Error('total must be an integer');
  const sum = weights.reduce((a, b) => a + b, 0);
  if (weights.length === 0 || sum <= 0) throw new Error('weights must be positive');
  const sign = total < 0 ? -1 : 1;
  const abs = Math.abs(total);
  const raw = weights.map((w) => (abs * w) / sum);
  const parts = raw.map(Math.floor);
  let leftover = abs - parts.reduce((a, b) => a + b, 0);
  const order = raw
    .map((r, i) => ({ i, frac: r - Math.floor(r) }))
    .sort((a, b) => b.frac - a.frac || a.i - b.i);
  for (let k = 0; leftover > 0; k = (k + 1) % order.length, leftover--) parts[order[k].i] += 1;
  return parts.map((p) => p * sign);
}

export function calculateSplits(amountMinor: number, type: SplitType, inputs: SplitInput[]): SplitResult[] {
  if (!Number.isInteger(amountMinor) || amountMinor <= 0) throw new AppError(400, 'Amount must be a positive integer (minor units)');
  if (inputs.length === 0) throw new AppError(400, 'At least one participant is required');
  const ids = new Set(inputs.map((i) => i.userId));
  if (ids.size !== inputs.length) throw new AppError(400, 'Duplicate participant in split');

  switch (type) {
    case 'EQUAL': {
      const parts = allocate(amountMinor, inputs.map(() => 1));
      return inputs.map((p, i) => ({ userId: p.userId, owedMinor: parts[i], shareValue: null }));
    }
    case 'EXACT': {
      const values = inputs.map((p) => p.value ?? NaN);
      if (values.some((v) => !Number.isInteger(v) || v < 0)) throw new AppError(400, 'Exact amounts must be non-negative integers');
      const sum = values.reduce((a, b) => a + b, 0);
      if (sum !== amountMinor) throw new AppError(400, `Exact amounts add up to ${sum}, expected ${amountMinor}`);
      return inputs.map((p, i) => ({ userId: p.userId, owedMinor: values[i], shareValue: null }));
    }
    case 'PERCENT': {
      const values = inputs.map((p) => p.value ?? NaN);
      if (values.some((v) => !Number.isFinite(v) || v < 0)) throw new AppError(400, 'Percentages must be non-negative numbers');
      const sum = values.reduce((a, b) => a + b, 0);
      if (Math.abs(sum - 100) > 0.01) throw new AppError(400, `Percentages add up to ${sum.toFixed(2)}%, expected 100%`);
      const parts = allocate(amountMinor, values);
      return inputs.map((p, i) => ({ userId: p.userId, owedMinor: parts[i], shareValue: values[i] }));
    }
    case 'SHARES': {
      const values = inputs.map((p) => p.value ?? NaN);
      if (values.some((v) => !Number.isFinite(v) || v < 0)) throw new AppError(400, 'Shares must be non-negative numbers');
      if (values.reduce((a, b) => a + b, 0) <= 0) throw new AppError(400, 'Total shares must be greater than zero');
      const parts = allocate(amountMinor, values);
      return inputs.map((p, i) => ({ userId: p.userId, owedMinor: parts[i], shareValue: values[i] }));
    }
    default:
      throw new AppError(400, `Unknown split type ${type as string}`);
  }
}

export interface PayerInput {
  userId: string;
  amountMinor: number;
}

export function validatePayers(amountMinor: number, payers: PayerInput[]): void {
  if (payers.length === 0) throw new AppError(400, 'At least one payer is required');
  if (new Set(payers.map((p) => p.userId)).size !== payers.length) throw new AppError(400, 'Duplicate payer');
  if (payers.some((p) => !Number.isInteger(p.amountMinor) || p.amountMinor < 0)) throw new AppError(400, 'Paid amounts must be non-negative integers');
  const sum = payers.reduce((a, p) => a + p.amountMinor, 0);
  if (sum !== amountMinor) throw new AppError(400, `Paid amounts add up to ${sum}, expected ${amountMinor}`);
}
