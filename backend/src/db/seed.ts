/**
 * Seeds reference data (always, idempotent) and demo data (only on an empty DB).
 * Demo logins:  aarav@demo.dev / priya@demo.dev / rohan@demo.dev / sneha@demo.dev  – password: password123
 *               or phone +919999900001 (OTP printed in the server console)
 */
import bcrypt from 'bcryptjs';
import { eq, sql } from 'drizzle-orm';
import { db, pool } from './client';
import { categories, comments, currencies, groupMembers, groups, settlements, users } from './schema';
import { createExpense } from '../services/expense.service';
import { ensureFriendship } from '../services/people.service';

export const CATEGORIES = [
  { id: 'general', name: 'General', icon: 'receipt_long', color: '#78909C' },
  { id: 'food', name: 'Food & dining', icon: 'restaurant', color: '#F4511E' },
  { id: 'groceries', name: 'Groceries', icon: 'local_grocery_store', color: '#7CB342' },
  { id: 'coffee', name: 'Coffee & snacks', icon: 'local_cafe', color: '#8D6E63' },
  { id: 'drinks', name: 'Drinks', icon: 'local_bar', color: '#AB47BC' },
  { id: 'rent', name: 'Rent', icon: 'home', color: '#3949AB' },
  { id: 'electricity', name: 'Electricity', icon: 'bolt', color: '#FDD835' },
  { id: 'internet', name: 'Internet', icon: 'wifi', color: '#039BE5' },
  { id: 'water', name: 'Water', icon: 'water_drop', color: '#26C6DA' },
  { id: 'mobile', name: 'Mobile', icon: 'phone_android', color: '#5C6BC0' },
  { id: 'household', name: 'Household', icon: 'cleaning_services', color: '#26A69A' },
  { id: 'maintenance', name: 'Maintenance', icon: 'build', color: '#6D4C41' },
  { id: 'flights', name: 'Flights', icon: 'flight', color: '#1E88E5' },
  { id: 'taxi', name: 'Taxi', icon: 'local_taxi', color: '#FFB300' },
  { id: 'fuel', name: 'Fuel', icon: 'local_gas_station', color: '#E53935' },
  { id: 'car', name: 'Car & transport', icon: 'directions_car', color: '#546E7A' },
  { id: 'hotel', name: 'Hotel', icon: 'hotel', color: '#8E24AA' },
  { id: 'shopping', name: 'Shopping', icon: 'shopping_bag', color: '#EC407A' },
  { id: 'entertainment', name: 'Entertainment', icon: 'movie', color: '#D81B60' },
  { id: 'games', name: 'Games', icon: 'sports_esports', color: '#7E57C2' },
  { id: 'health', name: 'Medical', icon: 'medical_services', color: '#43A047' },
  { id: 'fitness', name: 'Fitness', icon: 'fitness_center', color: '#00897B' },
  { id: 'gifts', name: 'Gifts', icon: 'card_giftcard', color: '#F06292' },
  { id: 'education', name: 'Education', icon: 'school', color: '#3F51B5' },
  { id: 'pets', name: 'Pets', icon: 'pets', color: '#A1887F' },
].map((c, i) => ({ ...c, sortOrder: i }));

// Approximate units per 1 USD – edit in the app (Account → Exchange rates).
export const CURRENCIES = [
  { code: 'INR', name: 'Indian Rupee', symbol: '₹', decimals: 2, usdRate: 84 },
  { code: 'USD', name: 'US Dollar', symbol: '$', decimals: 2, usdRate: 1 },
  { code: 'EUR', name: 'Euro', symbol: '€', decimals: 2, usdRate: 0.92 },
  { code: 'GBP', name: 'British Pound', symbol: '£', decimals: 2, usdRate: 0.78 },
  { code: 'AED', name: 'UAE Dirham', symbol: 'AED', decimals: 2, usdRate: 3.67 },
  { code: 'SGD', name: 'Singapore Dollar', symbol: 'S$', decimals: 2, usdRate: 1.34 },
  { code: 'THB', name: 'Thai Baht', symbol: '฿', decimals: 2, usdRate: 34 },
  { code: 'JPY', name: 'Japanese Yen', symbol: '¥', decimals: 0, usdRate: 150 },
  { code: 'AUD', name: 'Australian Dollar', symbol: 'A$', decimals: 2, usdRate: 1.52 },
  { code: 'CAD', name: 'Canadian Dollar', symbol: 'C$', decimals: 2, usdRate: 1.37 },
];

export async function seedReference() {
  for (const c of CATEGORIES) {
    await db.insert(categories).values(c).onConflictDoUpdate({ target: categories.id, set: { name: c.name, icon: c.icon, color: c.color, sortOrder: c.sortOrder } });
  }
  for (const c of CURRENCIES) {
    await db.insert(currencies).values(c).onConflictDoNothing();
  }
}

const daysAgo = (n: number) => new Date(Date.now() - n * 86_400_000);
const rs = (rupees: number) => Math.round(rupees * 100);

async function seedDemo() {
  const [{ count }] = await db.select({ count: sql<number>`count(*)::int` }).from(users);
  if (count > 0) {
    console.log('• users exist – skipping demo data');
    return;
  }
  const passwordHash = await bcrypt.hash('password123', 10);
  const mk = (name: string, email: string, color: string, phone?: string) =>
    db
      .insert(users)
      .values({ name, email, phone, passwordHash, avatarColor: color })
      .returning()
      .then((r) => r[0]);
  const aarav = await mk('Aarav Sharma', 'aarav@demo.dev', '#00897B', '+919999900001');
  const priya = await mk('Priya Patel', 'priya@demo.dev', '#5E35B1');
  const rohan = await mk('Rohan Mehta', 'rohan@demo.dev', '#FB8C00');
  const sneha = await mk('Sneha Iyer', 'sneha@demo.dev', '#D81B60');
  const [kabir] = await db.insert(users).values({ name: 'Kabir (guest)', isGuest: true, createdById: aarav.id, avatarColor: '#3949AB' }).returning();

  const all = [aarav, priya, rohan, sneha, kabir];
  for (let i = 0; i < all.length; i++) for (let j = i + 1; j < all.length; j++) await ensureFriendship(all[i].id, all[j].id);

  // ---- Goa trip ----
  const [goa] = await db.insert(groups).values({ name: 'Goa Trip', type: 'TRIP', createdById: aarav.id, simplifyDebts: true }).returning();
  await db.insert(groupMembers).values([
    { groupId: goa.id, userId: aarav.id, role: 'ADMIN' },
    { groupId: goa.id, userId: priya.id },
    { groupId: goa.id, userId: rohan.id },
    { groupId: goa.id, userId: kabir.id },
  ]);
  const goaAll = [aarav, priya, rohan, kabir].map((u) => ({ userId: u.id }));
  await createExpense(aarav.id, { groupId: goa.id, description: 'Flights BOM → GOI', amountMinor: rs(18400), currency: 'INR', categoryId: 'flights', splitType: 'EQUAL', splits: goaAll, date: daysAgo(40) });
  await createExpense(priya.id, { groupId: goa.id, description: 'Beach villa (3 nights)', amountMinor: rs(24000), currency: 'INR', categoryId: 'hotel', splitType: 'EQUAL', splits: goaAll, date: daysAgo(38) });
  const dinner = await createExpense(rohan.id, {
    groupId: goa.id,
    description: 'Seafood dinner at Thalassa',
    amountMinor: rs(6250),
    currency: 'INR',
    categoryId: 'food',
    splitType: 'SHARES',
    splits: [
      { userId: aarav.id, value: 1 },
      { userId: priya.id, value: 1 },
      { userId: rohan.id, value: 2 },
      { userId: kabir.id, value: 1 },
    ],
    date: daysAgo(37),
  });
  await createExpense(aarav.id, {
    groupId: goa.id,
    description: 'Scooter rentals',
    amountMinor: rs(3600),
    currency: 'INR',
    categoryId: 'car',
    splitType: 'EXACT',
    payers: [
      { userId: aarav.id, amountMinor: rs(2000) },
      { userId: priya.id, amountMinor: rs(1600) },
    ],
    splits: [
      { userId: aarav.id, value: rs(900) },
      { userId: priya.id, value: rs(900) },
      { userId: rohan.id, value: rs(1200) },
      { userId: kabir.id, value: rs(600) },
    ],
    date: daysAgo(36),
  });
  await createExpense(kabir.id, { groupId: goa.id, description: 'Cocktails', amountMinor: rs(2800), currency: 'INR', categoryId: 'drinks', splitType: 'EQUAL', splits: goaAll, date: daysAgo(36) });
  await db.insert(comments).values({ expenseId: dinner.id, userId: priya.id, body: 'Rohan had two lobsters, hence 2 shares 😄' });
  await db.insert(settlements).values({ groupId: goa.id, fromUserId: rohan.id, toUserId: aarav.id, amountMinor: rs(3000), currency: 'INR', method: 'upi', createdById: rohan.id, date: daysAgo(20) });

  // ---- Flat ----
  const [flat] = await db.insert(groups).values({ name: 'Flat 302', type: 'HOME', createdById: aarav.id, simplifyDebts: false }).returning();
  await db.insert(groupMembers).values([
    { groupId: flat.id, userId: aarav.id, role: 'ADMIN' },
    { groupId: flat.id, userId: sneha.id },
    { groupId: flat.id, userId: priya.id },
  ]);
  const flatAll = [aarav, sneha, priya].map((u) => ({ userId: u.id }));
  for (let m = 4; m >= 0; m--) {
    await createExpense(aarav.id, { groupId: flat.id, description: 'Rent', amountMinor: rs(45000), currency: 'INR', categoryId: 'rent', splitType: 'EQUAL', splits: flatAll, date: daysAgo(m * 30 + 2) });
    await createExpense(sneha.id, { groupId: flat.id, description: 'Electricity bill', amountMinor: rs(2100 + m * 180), currency: 'INR', categoryId: 'electricity', splitType: 'EQUAL', splits: flatAll, date: daysAgo(m * 30 + 8) });
    await createExpense(priya.id, { groupId: flat.id, description: 'Groceries – BigBasket', amountMinor: rs(3200 + m * 210), currency: 'INR', categoryId: 'groceries', splitType: 'EQUAL', splits: flatAll, date: daysAgo(m * 30 + 12) });
  }
  // flatmates pay Aarav back each month (except the current one)
  for (let m = 4; m >= 1; m--) {
    for (const u of [sneha, priya]) {
      await db.insert(settlements).values({ groupId: flat.id, fromUserId: u.id, toUserId: aarav.id, amountMinor: rs(15000), currency: 'INR', method: 'upi', createdById: u.id, date: daysAgo(m * 30 - 5) });
    }
  }
  await createExpense(sneha.id, {
    groupId: flat.id,
    description: 'WiFi – ACT Fibernet',
    amountMinor: rs(1180),
    currency: 'INR',
    categoryId: 'internet',
    splitType: 'PERCENT',
    splits: [
      { userId: aarav.id, value: 40 },
      { userId: sneha.id, value: 30 },
      { userId: priya.id, value: 30 },
    ],
    date: daysAgo(3),
    repeat: 'MONTHLY',
  });

  // ---- Non-group + multi-currency ----
  await createExpense(aarav.id, { description: 'Concert tickets', amountMinor: rs(5000), currency: 'INR', categoryId: 'entertainment', splitType: 'EQUAL', splits: [{ userId: aarav.id }, { userId: sneha.id }], date: daysAgo(5) });
  await createExpense(rohan.id, { description: 'Dubai airport lunch', amountMinor: 18000, currency: 'AED', categoryId: 'food', splitType: 'EQUAL', splits: [{ userId: aarav.id }, { userId: rohan.id }], date: daysAgo(15) });

  const memberCheck = await db.select().from(groupMembers).where(eq(groupMembers.groupId, goa.id));
  console.log(`• demo data: 5 users, 2 groups (${memberCheck.length} in Goa Trip), expenses, payments, comments`);
}

async function main() {
  await seedReference();
  console.log(`• ${CATEGORIES.length} categories, ${CURRENCIES.length} currencies`);
  if (process.env.SEED_DEMO !== 'false') await seedDemo();
  console.log('✓ seed complete');
  await pool.end();
}

if (require.main === module) {
  main().catch(async (e) => {
    console.error(e);
    await pool.end();
    process.exit(1);
  });
}
