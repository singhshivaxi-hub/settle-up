import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { Router } from 'express';
import multer from 'multer';
import { z } from 'zod';
import { and, asc, eq, inArray } from 'drizzle-orm';
import { db } from '../../db/client';
import { categories, comments, expensePayers, expenseSplits, expenses, groups, recurringExpenses, users } from '../../db/schema';
import { config } from '../../config';
import { parse } from '../../lib/validate';
import { badRequest } from '../../lib/errors';
import { publicUser } from '../../lib/present';
import { logActivity } from '../../lib/activity';
import { assertCanAccessExpense, groupMemberIds, loadExpense, usersByIds } from '../../services/ledger.service';
import { createExpense, expenseInput, updateExpense } from '../../services/expense.service';

export const router = Router();

const receiptsDir = path.join(config.uploadDir, 'receipts');
fs.mkdirSync(receiptsDir, { recursive: true });

const upload = multer({
  storage: multer.diskStorage({
    destination: receiptsDir,
    filename: (_req, file, cb) => cb(null, `${crypto.randomUUID()}${path.extname(file.originalname).toLowerCase() || '.jpg'}`),
  }),
  limits: { fileSize: config.maxUploadMb * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    const ok = /^image\/(jpeg|png|webp|heic|heif)$/.test(file.mimetype) || file.mimetype === 'application/pdf' || file.mimetype === 'application/octet-stream';
    if (!ok) return cb(badRequest('Receipt must be an image or PDF'));
    cb(null, true);
  },
});

const receiptUrl = (p: string | null) => (p ? `/uploads/${p}` : null);

async function audienceFor(e: { groupId: string | null; payers: { userId: string }[]; splits: { userId: string }[] }) {
  return e.groupId ? groupMemberIds(e.groupId) : [...new Set([...e.payers, ...e.splits].map((x) => x.userId))];
}

/** Full expense detail payload used by GET / POST / PUT. */
async function detail(id: string) {
  const e = await db.query.expenses.findFirst({ where: eq(expenses.id, id) });
  if (!e) throw badRequest('Expense not found');
  const [payers, splits, cat, group, recurring, commentRows] = await Promise.all([
    db.select().from(expensePayers).where(eq(expensePayers.expenseId, id)),
    db.select().from(expenseSplits).where(eq(expenseSplits.expenseId, id)),
    db.query.categories.findFirst({ where: eq(categories.id, e.categoryId) }),
    e.groupId ? db.query.groups.findFirst({ where: eq(groups.id, e.groupId) }) : null,
    e.recurringId ? db.query.recurringExpenses.findFirst({ where: eq(recurringExpenses.id, e.recurringId) }) : null,
    db.select().from(comments).where(eq(comments.expenseId, id)).orderBy(asc(comments.createdAt)),
  ]);
  const people = await usersByIds([e.createdById, e.updatedById ?? e.createdById, ...payers.map((p) => p.userId), ...splits.map((s) => s.userId), ...commentRows.map((c) => c.userId)]);
  const pu = (uid: string) => publicUser(people.get(uid)!);
  return {
    expense: {
      id: e.id,
      groupId: e.groupId,
      group: group ? { id: group.id, name: group.name, type: group.type } : null,
      description: e.description,
      amountMinor: e.amountMinor,
      currency: e.currency,
      date: e.date,
      notes: e.notes,
      splitType: e.splitType,
      category: cat,
      receiptUrl: receiptUrl(e.receiptPath),
      createdBy: pu(e.createdById),
      updatedBy: e.updatedById ? pu(e.updatedById) : null,
      createdAt: e.createdAt,
      updatedAt: e.updatedAt,
      deleted: !!e.deletedAt,
      recurring: recurring ? { id: recurring.id, frequency: recurring.frequency, nextRunAt: recurring.nextRunAt, active: recurring.active } : null,
      payers: payers.map((p) => ({ user: pu(p.userId), amountMinor: p.amountMinor })),
      splits: splits.map((s) => ({ user: pu(s.userId), owedMinor: s.owedMinor, shareValue: s.shareValue })),
    },
    comments: commentRows.map((c) => ({ id: c.id, body: c.body, createdAt: c.createdAt, user: pu(c.userId) })),
  };
}

router.post('/', async (req, res) => {
  const input = parse(expenseInput, req.body);
  const e = await createExpense(req.userId, input);
  res.status(201).json(await detail(e.id));
});

router.get('/:id', async (req, res) => {
  const e = await loadExpense(req.params.id);
  await assertCanAccessExpense(e, req.userId);
  res.json(await detail(e.id));
});

router.put('/:id', async (req, res) => {
  const e = await loadExpense(req.params.id);
  await assertCanAccessExpense(e, req.userId);
  const input = parse(expenseInput, req.body);
  await updateExpense(req.userId, e.id, input);
  res.json(await detail(e.id));
});

router.delete('/:id', async (req, res) => {
  const e = await loadExpense(req.params.id);
  await assertCanAccessExpense(e, req.userId);
  const audience = await audienceFor(e);
  const group = e.groupId ? await db.query.groups.findFirst({ where: eq(groups.id, e.groupId) }) : null;
  await db.transaction(async (tx) => {
    await tx.update(expenses).set({ deletedAt: new Date(), updatedById: req.userId }).where(eq(expenses.id, e.id));
    await logActivity(tx, {
      type: 'EXPENSE_DELETED',
      actorId: req.userId,
      groupId: e.groupId,
      expenseId: e.id,
      involvedUserIds: audience,
      data: { description: e.description, amountMinor: e.amountMinor, currency: e.currency, groupName: group?.name },
    });
  });
  res.status(204).end();
});

// ---------- Receipt ----------
router.post('/:id/receipt', upload.single('file'), async (req, res) => {
  const e = await loadExpense(String(req.params.id));
  await assertCanAccessExpense(e, req.userId);
  if (!req.file) throw badRequest('Attach the receipt as multipart field "file"');
  if (e.receiptPath) fs.rm(path.join(config.uploadDir, e.receiptPath), { force: true }, () => undefined);
  const rel = `receipts/${req.file.filename}`;
  await db.update(expenses).set({ receiptPath: rel }).where(eq(expenses.id, e.id));
  res.status(201).json({ receiptUrl: receiptUrl(rel) });
});

router.delete('/:id/receipt', async (req, res) => {
  const e = await loadExpense(req.params.id);
  await assertCanAccessExpense(e, req.userId);
  if (e.receiptPath) fs.rm(path.join(config.uploadDir, e.receiptPath), { force: true }, () => undefined);
  await db.update(expenses).set({ receiptPath: null }).where(eq(expenses.id, e.id));
  res.status(204).end();
});

// ---------- Comments ----------
router.get('/:id/comments', async (req, res) => {
  const e = await loadExpense(req.params.id);
  await assertCanAccessExpense(e, req.userId);
  res.json({ comments: (await detail(e.id)).comments });
});

router.post('/:id/comments', async (req, res) => {
  const e = await loadExpense(req.params.id);
  await assertCanAccessExpense(e, req.userId);
  const body = parse(z.object({ body: z.string().trim().min(1).max(1000) }), req.body);
  const audience = await audienceFor(e);
  const [c] = await db.transaction(async (tx) => {
    const r = await tx.insert(comments).values({ expenseId: e.id, userId: req.userId, body: body.body }).returning();
    await logActivity(tx, {
      type: 'COMMENT_ADDED',
      actorId: req.userId,
      groupId: e.groupId,
      expenseId: e.id,
      involvedUserIds: audience,
      data: { description: e.description, comment: body.body.slice(0, 140) },
    });
    return r;
  });
  const me = await db.query.users.findFirst({ where: eq(users.id, req.userId) });
  res.status(201).json({ comment: { id: c.id, body: c.body, createdAt: c.createdAt, user: publicUser(me!) } });
});

router.delete('/:id/comments/:commentId', async (req, res) => {
  const deleted = await db
    .delete(comments)
    .where(and(eq(comments.id, req.params.commentId), eq(comments.expenseId, req.params.id), eq(comments.userId, req.userId)))
    .returning();
  if (!deleted.length) throw badRequest('Comment not found or not yours');
  res.status(204).end();
});

// ---------- Recurring ----------
export const recurringRouter = Router();

recurringRouter.get('/', async (req, res) => {
  const rows = await db.select().from(recurringExpenses).where(and(eq(recurringExpenses.createdById, req.userId), eq(recurringExpenses.active, true)));
  const gs = rows.some((r) => r.groupId)
    ? await db
        .select()
        .from(groups)
        .where(
          inArray(
            groups.id,
            rows.filter((r) => r.groupId).map((r) => r.groupId!),
          ),
        )
    : [];
  const names = new Map(gs.map((g) => [g.id, g.name]));
  res.json({
    recurring: rows.map((r) => {
      const t = r.template as { description: string; amountMinor: number; currency: string; categoryId: string };
      return {
        id: r.id,
        frequency: r.frequency,
        nextRunAt: r.nextRunAt,
        groupId: r.groupId,
        groupName: r.groupId ? (names.get(r.groupId) ?? null) : null,
        description: t.description,
        amountMinor: t.amountMinor,
        currency: t.currency,
        categoryId: t.categoryId,
      };
    }),
  });
});

recurringRouter.delete('/:id', async (req, res) => {
  const r = await db
    .update(recurringExpenses)
    .set({ active: false })
    .where(and(eq(recurringExpenses.id, req.params.id), eq(recurringExpenses.createdById, req.userId)))
    .returning();
  if (!r.length) throw badRequest('Recurring expense not found');
  res.status(204).end();
});
