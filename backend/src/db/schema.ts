/**
 * Settle Up – database schema (Drizzle ORM / PostgreSQL)
 * All money is stored as integers in the currency's minor unit (paise, cents…).
 */
import { relations } from 'drizzle-orm';
import {
  boolean,
  doublePrecision,
  index,
  integer,
  jsonb,
  pgEnum,
  pgTable,
  primaryKey,
  text,
  timestamp,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';

const ts = (name: string) => timestamp(name, { withTimezone: true, mode: 'date' });
const createdAt = () => ts('created_at').notNull().defaultNow();
const updatedAt = () =>
  ts('updated_at')
    .notNull()
    .defaultNow()
    .$onUpdate(() => new Date());

// ---------- Enums ----------
export const groupType = pgEnum('group_type', ['TRIP', 'HOME', 'COUPLE', 'OTHER']);
export const memberRole = pgEnum('member_role', ['ADMIN', 'MEMBER']);
export const splitType = pgEnum('split_type', ['EQUAL', 'EXACT', 'PERCENT', 'SHARES']);
export const frequency = pgEnum('frequency', ['WEEKLY', 'MONTHLY', 'YEARLY']);
export const activityType = pgEnum('activity_type', [
  'GROUP_CREATED',
  'GROUP_UPDATED',
  'GROUP_DELETED',
  'MEMBER_ADDED',
  'MEMBER_REMOVED',
  'FRIEND_ADDED',
  'EXPENSE_ADDED',
  'EXPENSE_UPDATED',
  'EXPENSE_DELETED',
  'SETTLEMENT_ADDED',
  'SETTLEMENT_DELETED',
  'COMMENT_ADDED',
]);

// ---------- Users & auth ----------
export const users = pgTable('users', {
  id: uuid('id').primaryKey().defaultRandom(),
  name: text('name').notNull(),
  email: text('email').unique(),
  phone: text('phone').unique(),
  passwordHash: text('password_hash'),
  avatarColor: text('avatar_color').notNull().default('#00897B'),
  defaultCurrency: text('default_currency').notNull().default('INR'),
  /** Placeholder member without an account (Splid/Tricount style). Registering later
   *  with the same email/phone converts the guest into a real user. */
  isGuest: boolean('is_guest').notNull().default(false),
  createdById: uuid('created_by_id'),
  createdAt: createdAt(),
  updatedAt: updatedAt(),
});

export const refreshTokens = pgTable(
  'refresh_tokens',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    tokenHash: text('token_hash').notNull().unique(),
    expiresAt: ts('expires_at').notNull(),
    revokedAt: ts('revoked_at'),
    createdAt: createdAt(),
  },
  (t) => [index('refresh_tokens_user_idx').on(t.userId)],
);

export const otpCodes = pgTable(
  'otp_codes',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    phone: text('phone').notNull(),
    codeHash: text('code_hash').notNull(),
    expiresAt: ts('expires_at').notNull(),
    consumedAt: ts('consumed_at'),
    attempts: integer('attempts').notNull().default(0),
    createdAt: createdAt(),
  },
  (t) => [index('otp_phone_idx').on(t.phone)],
);

/** Stored in both directions (A→B and B→A) so lookups are one indexed query. */
export const friendships = pgTable(
  'friendships',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    friendId: uuid('friend_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    createdAt: createdAt(),
  },
  (t) => [uniqueIndex('friendship_pair_uq').on(t.userId, t.friendId)],
);

// ---------- Groups ----------
export const groups = pgTable('groups', {
  id: uuid('id').primaryKey().defaultRandom(),
  name: text('name').notNull(),
  type: groupType('type').notNull().default('OTHER'),
  simplifyDebts: boolean('simplify_debts').notNull().default(true),
  defaultCurrency: text('default_currency').notNull().default('INR'),
  createdById: uuid('created_by_id')
    .notNull()
    .references(() => users.id),
  createdAt: createdAt(),
  updatedAt: updatedAt(),
  deletedAt: ts('deleted_at'),
});

export const groupMembers = pgTable(
  'group_members',
  {
    groupId: uuid('group_id')
      .notNull()
      .references(() => groups.id, { onDelete: 'cascade' }),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    role: memberRole('role').notNull().default('MEMBER'),
    joinedAt: ts('joined_at').notNull().defaultNow(),
  },
  (t) => [primaryKey({ columns: [t.groupId, t.userId] }), index('group_members_user_idx').on(t.userId)],
);

// ---------- Reference data ----------
export const categories = pgTable('categories', {
  id: text('id').primaryKey(), // slug, e.g. "food"
  name: text('name').notNull(),
  icon: text('icon').notNull(), // Material Symbols name, e.g. "restaurant"
  color: text('color').notNull(), // hex
  sortOrder: integer('sort_order').notNull().default(0),
});

export const currencies = pgTable('currencies', {
  code: text('code').primaryKey(), // ISO 4217
  name: text('name').notNull(),
  symbol: text('symbol').notNull(),
  decimals: integer('decimals').notNull().default(2),
  /** Units of this currency per 1 USD. Editable; conversions are display-only. */
  usdRate: doublePrecision('usd_rate').notNull(),
  updatedAt: updatedAt(),
});

// ---------- Expenses ----------
export const recurringExpenses = pgTable(
  'recurring_expenses',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    groupId: uuid('group_id').references(() => groups.id, { onDelete: 'cascade' }),
    createdById: uuid('created_by_id')
      .notNull()
      .references(() => users.id),
    frequency: frequency('frequency').notNull(),
    nextRunAt: ts('next_run_at').notNull(),
    active: boolean('active').notNull().default(true),
    /** Snapshot of the create-expense payload used to spawn each occurrence */
    template: jsonb('template').notNull(),
    createdAt: createdAt(),
  },
  (t) => [index('recurring_due_idx').on(t.active, t.nextRunAt)],
);

export const expenses = pgTable(
  'expenses',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    groupId: uuid('group_id').references(() => groups.id, { onDelete: 'cascade' }),
    description: text('description').notNull(),
    categoryId: text('category_id')
      .notNull()
      .default('general')
      .references(() => categories.id),
    amountMinor: integer('amount_minor').notNull(),
    currency: text('currency').notNull().default('INR'),
    date: ts('date').notNull().defaultNow(),
    notes: text('notes'),
    receiptPath: text('receipt_path'),
    splitType: splitType('split_type').notNull().default('EQUAL'),
    createdById: uuid('created_by_id')
      .notNull()
      .references(() => users.id),
    updatedById: uuid('updated_by_id').references(() => users.id),
    recurringId: uuid('recurring_id').references(() => recurringExpenses.id, { onDelete: 'set null' }),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
    deletedAt: ts('deleted_at'),
  },
  (t) => [index('expenses_group_date_idx').on(t.groupId, t.date)],
);

export const expensePayers = pgTable(
  'expense_payers',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    expenseId: uuid('expense_id')
      .notNull()
      .references(() => expenses.id, { onDelete: 'cascade' }),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id),
    amountMinor: integer('amount_minor').notNull(),
  },
  (t) => [uniqueIndex('expense_payer_uq').on(t.expenseId, t.userId), index('expense_payers_user_idx').on(t.userId)],
);

export const expenseSplits = pgTable(
  'expense_splits',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    expenseId: uuid('expense_id')
      .notNull()
      .references(() => expenses.id, { onDelete: 'cascade' }),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id),
    owedMinor: integer('owed_minor').notNull(),
    /** Raw input for PERCENT (e.g. 33.33) or SHARES (e.g. 2). Null for EQUAL/EXACT. */
    shareValue: doublePrecision('share_value'),
  },
  (t) => [uniqueIndex('expense_split_uq').on(t.expenseId, t.userId), index('expense_splits_user_idx').on(t.userId)],
);

export const settlements = pgTable(
  'settlements',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    groupId: uuid('group_id').references(() => groups.id, { onDelete: 'cascade' }),
    fromUserId: uuid('from_user_id')
      .notNull()
      .references(() => users.id),
    toUserId: uuid('to_user_id')
      .notNull()
      .references(() => users.id),
    amountMinor: integer('amount_minor').notNull(),
    currency: text('currency').notNull().default('INR'),
    date: ts('date').notNull().defaultNow(),
    method: text('method'), // cash, upi, bank…
    note: text('note'),
    createdById: uuid('created_by_id')
      .notNull()
      .references(() => users.id),
    createdAt: createdAt(),
    deletedAt: ts('deleted_at'),
  },
  (t) => [index('settlements_group_idx').on(t.groupId)],
);

export const comments = pgTable(
  'comments',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    expenseId: uuid('expense_id')
      .notNull()
      .references(() => expenses.id, { onDelete: 'cascade' }),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id),
    body: text('body').notNull(),
    createdAt: createdAt(),
  },
  (t) => [index('comments_expense_idx').on(t.expenseId)],
);

export const activities = pgTable(
  'activities',
  {
    id: uuid('id').primaryKey().defaultRandom(),
    type: activityType('type').notNull(),
    actorId: uuid('actor_id')
      .notNull()
      .references(() => users.id),
    groupId: uuid('group_id').references(() => groups.id, { onDelete: 'cascade' }),
    expenseId: uuid('expense_id'),
    settlementId: uuid('settlement_id'),
    /** Everyone who should see this entry in their feed */
    involvedUserIds: uuid('involved_user_ids').array().notNull(),
    data: jsonb('data').notNull().default({}),
    createdAt: createdAt(),
  },
  (t) => [index('activities_created_idx').on(t.createdAt), index('activities_involved_idx').using('gin', t.involvedUserIds)],
);

// ---------- Relations (for db.query.* with nested loading) ----------
export const usersRelations = relations(users, ({ many }) => ({
  memberships: many(groupMembers),
}));

export const groupsRelations = relations(groups, ({ many, one }) => ({
  members: many(groupMembers),
  expenses: many(expenses),
  createdBy: one(users, { fields: [groups.createdById], references: [users.id] }),
}));

export const groupMembersRelations = relations(groupMembers, ({ one }) => ({
  group: one(groups, { fields: [groupMembers.groupId], references: [groups.id] }),
  user: one(users, { fields: [groupMembers.userId], references: [users.id] }),
}));

export const expensesRelations = relations(expenses, ({ many, one }) => ({
  payers: many(expensePayers),
  splits: many(expenseSplits),
  comments: many(comments),
  category: one(categories, { fields: [expenses.categoryId], references: [categories.id] }),
  group: one(groups, { fields: [expenses.groupId], references: [groups.id] }),
  createdBy: one(users, { fields: [expenses.createdById], references: [users.id] }),
}));

export const expensePayersRelations = relations(expensePayers, ({ one }) => ({
  expense: one(expenses, { fields: [expensePayers.expenseId], references: [expenses.id] }),
  user: one(users, { fields: [expensePayers.userId], references: [users.id] }),
}));

export const expenseSplitsRelations = relations(expenseSplits, ({ one }) => ({
  expense: one(expenses, { fields: [expenseSplits.expenseId], references: [expenses.id] }),
  user: one(users, { fields: [expenseSplits.userId], references: [users.id] }),
}));

export const commentsRelations = relations(comments, ({ one }) => ({
  expense: one(expenses, { fields: [comments.expenseId], references: [expenses.id] }),
  user: one(users, { fields: [comments.userId], references: [users.id] }),
}));

export const settlementsRelations = relations(settlements, ({ one }) => ({
  fromUser: one(users, { fields: [settlements.fromUserId], references: [users.id] }),
  toUser: one(users, { fields: [settlements.toUserId], references: [users.id] }),
  group: one(groups, { fields: [settlements.groupId], references: [groups.id] }),
}));

export const activitiesRelations = relations(activities, ({ one }) => ({
  actor: one(users, { fields: [activities.actorId], references: [users.id] }),
  group: one(groups, { fields: [activities.groupId], references: [groups.id] }),
}));

export type User = typeof users.$inferSelect;
export type Group = typeof groups.$inferSelect;
export type Expense = typeof expenses.$inferSelect;
export type Settlement = typeof settlements.$inferSelect;
