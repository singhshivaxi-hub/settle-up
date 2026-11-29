/** Display-only currency conversion using an editable USD-based rate table. */
export interface CurrencyInfo {
  code: string;
  decimals: number;
  usdRate: number; // units per 1 USD
}

export function convertMinor(amountMinor: number, from: CurrencyInfo, to: CurrencyInfo): number {
  if (from.code === to.code) return amountMinor;
  const major = amountMinor / 10 ** from.decimals;
  const usd = major / from.usdRate;
  return Math.round(usd * to.usdRate * 10 ** to.decimals);
}

/** Sums a per-currency map into one target currency. */
export function totalIn(target: CurrencyInfo, amounts: Map<string, number>, table: Map<string, CurrencyInfo>): number {
  let sum = 0;
  for (const [code, amt] of amounts) {
    const info = table.get(code);
    if (!info) continue;
    sum += convertMinor(amt, info, target);
  }
  return sum;
}
