import fs from 'node:fs';
import path from 'node:path';
import request from 'supertest';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createApp } from '../src/app';
import { pool } from '../src/db/client';
import { runDueRecurring } from '../src/jobs/recurring';

const app = createApp();
const api = (p: string) => `/api/v1${p}`;

interface Session {
  id: string;
  token: string;
  refresh: string;
}

async function register(name: string, email: string): Promise<Session> {
  const r = await request(app).post(api('/auth/register')).send({ name, email, password: 'secret123' });
  expect(r.status).toBe(201);
  return { id: r.body.user.id, token: r.body.accessToken, refresh: r.body.refreshToken };
}
const auth = (s: Session) => ({ Authorization: `Bearer ${s.token}` });

let a: Session, b: Session, c: Session, outsider: Session;
let groupId: string;
let guestId: string;

beforeAll(async () => {
  a = await register('Alice', 'alice@test.dev');
  b = await register('Bob', 'bob@test.dev');
  c = await register('Cara', 'cara@test.dev');
  outsider = await register('Olly', 'olly@test.dev');
});

afterAll(async () => {
  await pool.end();
  fs.rmSync(path.resolve('uploads-test'), { recursive: true, force: true });
});

describe('auth', () => {
  it('rejects duplicate email and bad login', async () => {
    expect((await request(app).post(api('/auth/register')).send({ name: 'X', email: 'alice@test.dev', password: 'secret123' })).status).toBe(409);
    expect((await request(app).post(api('/auth/login')).send({ email: 'alice@test.dev', password: 'nope' })).status).toBe(401);
  });

  it('validates input with field details', async () => {
    const r = await request(app).post(api('/auth/register')).send({ name: '', email: 'bad', password: '1' });
    expect(r.status).toBe(400);
    expect(r.body.error.code).toBe('VALIDATION_ERROR');
  });

  it('requires a token for protected routes', async () => {
    expect((await request(app).get(api('/me'))).status).toBe(401);
    expect((await request(app).get(api('/me')).set({ Authorization: 'Bearer junk' })).status).toBe(401);
  });

  it('rotates refresh tokens and blocks reuse', async () => {
    const r = await request(app).post(api('/auth/refresh')).send({ refreshToken: a.refresh });
    expect(r.status).toBe(200);
    expect((await request(app).post(api('/auth/refresh')).send({ refreshToken: a.refresh })).status).toBe(401);
    a.refresh = r.body.refreshToken;
    a.token = r.body.accessToken;
  });

  it('phone OTP: new user needs a name, then logs in', async () => {
    const phone = '+919876543210';
    const req1 = await request(app).post(api('/auth/otp/request')).send({ phone });
    expect(req1.body.isNewUser).toBe(true);
    expect((await request(app).post(api('/auth/otp/verify')).send({ phone, code: '000000' })).status).toBe(400);
    const need = await request(app).post(api('/auth/otp/verify')).send({ phone, code: req1.body.devCode });
    expect(need.status).toBe(422);
    expect(need.body.error.code).toBe('NAME_REQUIRED');
    const ok = await request(app).post(api('/auth/otp/verify')).send({ phone, code: req1.body.devCode, name: 'Phone User' });
    expect(ok.status).toBe(200);
    expect(ok.body.user.phone).toBe(phone);
    // code is single-use
    expect((await request(app).post(api('/auth/otp/verify')).send({ phone, code: req1.body.devCode })).status).toBe(400);
  });
});

describe('groups, expenses, balances', () => {
  it('creates a group with existing users and a guest', async () => {
    const r = await request(app)
      .post(api('/groups'))
      .set(auth(a))
      .send({ name: 'Trip', type: 'TRIP', members: [{ userId: b.id }, { email: 'cara@test.dev' }, { name: 'Dev Guest', email: 'dev@test.dev' }] });
    expect(r.status).toBe(201);
    groupId = r.body.group.id;
    const d = await request(app).get(api(`/groups/${groupId}`)).set(auth(a));
    expect(d.body.members).toHaveLength(4);
    guestId = d.body.members.find((m: { user: { isGuest: boolean } }) => m.user.isGuest).user.id;
  });

  it('hides the group from non-members', async () => {
    expect((await request(app).get(api(`/groups/${groupId}`)).set(auth(outsider))).status).toBe(403);
  });

  it('adds an equal expense and computes balances', async () => {
    const r = await request(app)
      .post(api('/expenses'))
      .set(auth(a))
      .send({ groupId, description: 'Hotel', amountMinor: 1000, currency: 'INR', categoryId: 'hotel', splitType: 'EQUAL', splits: [a, b, c].map((s) => ({ userId: s.id })).concat([{ userId: guestId }]) });
    expect(r.status).toBe(201);
    expect(r.body.expense.splits.map((s: { owedMinor: number }) => s.owedMinor)).toEqual([250, 250, 250, 250]);
    const d = await request(app).get(api(`/groups/${groupId}`)).set(auth(a));
    expect(d.body.myBalances).toEqual([{ currency: 'INR', amountMinor: 750 }]);
  });

  it('rejects splits that do not add up and non-members', async () => {
    const bad = await request(app)
      .post(api('/expenses'))
      .set(auth(a))
      .send({ groupId, description: 'X', amountMinor: 1000, splitType: 'EXACT', splits: [{ userId: a.id, value: 300 }, { userId: b.id, value: 300 }] });
    expect(bad.status).toBe(400);
    const nonMember = await request(app)
      .post(api('/expenses'))
      .set(auth(a))
      .send({ groupId, description: 'X', amountMinor: 1000, splits: [{ userId: outsider.id }] });
    expect(nonMember.status).toBe(400);
  });

  it('multi-payer + shares expense', async () => {
    const r = await request(app)
      .post(api('/expenses'))
      .set(auth(b))
      .send({
        groupId,
        description: 'Dinner',
        amountMinor: 900,
        splitType: 'SHARES',
        payers: [
          { userId: b.id, amountMinor: 600 },
          { userId: c.id, amountMinor: 300 },
        ],
        splits: [
          { userId: a.id, value: 1 },
          { userId: b.id, value: 1 },
          { userId: c.id, value: 1 },
        ],
      });
    expect(r.status).toBe(201);
  });

  it('net balances sum to zero and simplified transfers settle everyone', async () => {
    const d = await request(app).get(api(`/groups/${groupId}`)).set(auth(a));
    const total = d.body.members.flatMap((m: { balances: { amountMinor: number }[] }) => m.balances).reduce((s: number, x: { amountMinor: number }) => s + x.amountMinor, 0);
    expect(total).toBe(0);
    expect(d.body.transfers.length).toBeLessThanOrEqual(3);
  });

  it('settle up clears a balance', async () => {
    const before = await request(app).get(api(`/groups/${groupId}`)).set(auth(a));
    const guestTransfers = before.body.transfers.filter((x: { from: string }) => x.from === guestId);
    expect(guestTransfers.length).toBeGreaterThan(0);
    for (const t of guestTransfers) {
      const s = await request(app).post(api('/settlements')).set(auth(a)).send({ groupId, fromUserId: t.from, toUserId: t.to, amountMinor: t.amountMinor, currency: 'INR', method: 'cash' });
      expect(s.status).toBe(201);
    }
    const after = await request(app).get(api(`/groups/${groupId}`)).set(auth(a));
    expect(after.body.members.find((m: { user: { id: string } }) => m.user.id === guestId).balances).toEqual([]);
  });

  it('updates and deletes an expense with activity entries', async () => {
    const r = await request(app).post(api('/expenses')).set(auth(a)).send({ groupId, description: 'Taxi', amountMinor: 400, categoryId: 'taxi', splits: [{ userId: a.id }, { userId: b.id }] });
    const id = r.body.expense.id;
    const u = await request(app).put(api(`/expenses/${id}`)).set(auth(b)).send({ description: 'Taxi to airport', amountMinor: 600, categoryId: 'taxi', splits: [{ userId: a.id }, { userId: b.id }], payers: [{ userId: a.id, amountMinor: 600 }] });
    expect(u.status).toBe(200);
    expect(u.body.expense.amountMinor).toBe(600);
    expect(u.body.expense.updatedBy.id).toBe(b.id);
    expect((await request(app).delete(api(`/expenses/${id}`)).set(auth(a))).status).toBe(204);
    expect((await request(app).get(api(`/expenses/${id}`)).set(auth(a))).status).toBe(404);
    const feed = await request(app).get(api('/activity?limit=5')).set(auth(b));
    expect(feed.body.items.map((i: { type: string }) => i.type)).toEqual(expect.arrayContaining(['EXPENSE_DELETED', 'EXPENSE_UPDATED']));
  });

  it('comments and receipts', async () => {
    const r = await request(app).post(api('/expenses')).set(auth(a)).send({ groupId, description: 'Snacks', amountMinor: 200, splits: [{ userId: a.id }, { userId: c.id }] });
    const id = r.body.expense.id;
    expect((await request(app).post(api(`/expenses/${id}/comments`)).set(auth(c)).send({ body: 'thanks!' })).status).toBe(201);
    const png = Buffer.from('89504e470d0a1a0a0000000d4948445200000001000000010806000000', 'hex');
    const up = await request(app).post(api(`/expenses/${id}/receipt`)).set(auth(a)).attach('file', png, { filename: 'r.png', contentType: 'image/png' });
    expect(up.status).toBe(201);
    const file = await request(app).get(up.body.receiptUrl);
    expect(file.status).toBe(200);
    const d = await request(app).get(api(`/expenses/${id}`)).set(auth(c));
    expect(d.body.comments[0].body).toBe('thanks!');
    expect(d.body.expense.receiptUrl).toBe(up.body.receiptUrl);
  });

  it('exports CSV', async () => {
    const r = await request(app).get(api(`/groups/${groupId}/export.csv`)).set(auth(a));
    expect(r.status).toBe(200);
    expect(r.headers['content-type']).toContain('text/csv');
    expect(r.text.split('\n')[0]).toContain('Alice');
  });

  it('cannot remove a member with a balance', async () => {
    const d = await request(app).get(api(`/groups/${groupId}`)).set(auth(a));
    const withBalance = d.body.members.find((m: { user: { id: string }; balances: unknown[] }) => m.balances.length > 0 && m.user.id !== a.id);
    expect((await request(app).delete(api(`/groups/${groupId}/members/${withBalance.user.id}`)).set(auth(a))).status).toBe(400);
  });
});

describe('friends & non-group expenses', () => {
  it('lists group-mates as friends with balances', async () => {
    const r = await request(app).get(api('/friends')).set(auth(a));
    expect(r.body.friends.map((f: { user: { name: string } }) => f.user.name)).toEqual(expect.arrayContaining(['Bob', 'Cara']));
    expect(r.body.summary.currency).toBe('INR');
  });

  it('non-group expense only with friends', async () => {
    const no = await request(app).post(api('/expenses')).set(auth(a)).send({ description: 'Lunch', amountMinor: 500, splits: [{ userId: a.id }, { userId: outsider.id }] });
    expect(no.status).toBe(400);
    expect((await request(app).post(api('/friends')).set(auth(a)).send({ email: 'olly@test.dev' })).status).toBe(201);
    const yes = await request(app).post(api('/expenses')).set(auth(a)).send({ description: 'Lunch', amountMinor: 500, currency: 'USD', splits: [{ userId: a.id }, { userId: outsider.id }] });
    expect(yes.status).toBe(201);
    const f = await request(app).get(api(`/friends/${outsider.id}`)).set(auth(outsider));
    expect(f.status).toBe(200);
    const fr = await request(app).get(api(`/friends/${a.id}`)).set(auth(outsider));
    expect(fr.body.balances).toEqual([{ currency: 'USD', amountMinor: -250 }]);
    expect(fr.body.items).toHaveLength(1);
  });

  it('guest becomes a real user on registration with the same email', async () => {
    const r = await request(app).post(api('/auth/register')).send({ name: 'Dev Real', email: 'dev@test.dev', password: 'secret123' });
    expect(r.status).toBe(201);
    expect(r.body.user.id).toBe(guestId);
    expect(r.body.user.isGuest).toBe(false);
  });
});

describe('recurring + insights', () => {
  it('spawns due occurrences', async () => {
    const past = new Date(Date.now() - 65 * 86_400_000);
    const r = await request(app).post(api('/expenses')).set(auth(a)).send({ groupId, description: 'Netflix', amountMinor: 650, categoryId: 'entertainment', splits: [{ userId: a.id }, { userId: b.id }], date: past.toISOString(), repeat: 'MONTHLY' });
    expect(r.body.expense.recurring.frequency).toBe('MONTHLY');
    const created = await runDueRecurring();
    expect(created).toBe(2);
    expect(await runDueRecurring()).toBe(0);
    const list = await request(app).get(api('/recurring')).set(auth(a));
    expect(list.body.recurring).toHaveLength(1);
    expect((await request(app).delete(api(`/recurring/${list.body.recurring[0].id}`)).set(auth(a))).status).toBe(204);
  });

  it('returns insights in the requested currency', async () => {
    const r = await request(app).get(api('/insights?months=3&currency=USD')).set(auth(a));
    expect(r.status).toBe(200);
    expect(r.body.currency).toBe('USD');
    expect(r.body.byMonth).toHaveLength(3);
    expect(r.body.byCategory.length).toBeGreaterThan(0);
  });

  it('meta endpoints are public', async () => {
    const cats = await request(app).get(api('/meta/categories'));
    expect(cats.body.categories.length).toBeGreaterThan(10);
    const curs = await request(app).get(api('/meta/currencies'));
    expect(curs.body.currencies.find((c: { code: string }) => c.code === 'INR')).toBeTruthy();
  });
});
