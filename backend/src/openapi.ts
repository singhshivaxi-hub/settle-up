/** Minimal OpenAPI 3 spec served at /docs. Request bodies are generated from the zod schemas. */
import { z } from 'zod';
import { expenseInput } from './services/expense.service';
import { personRef } from './services/people.service';

const js = (s: z.ZodType) => z.toJSONSchema(s, { io: 'input', unrepresentable: 'any' }) as Record<string, unknown>;
const body = (schema: Record<string, unknown>) => ({ required: true, content: { 'application/json': { schema } } });

type Op = { summary: string; tag: string; auth?: boolean; body?: Record<string, unknown>; multipart?: boolean };
const routes: Record<string, Record<string, Op>> = {
  '/auth/register': { post: { tag: 'Auth', summary: 'Register with email + password', auth: false, body: js(z.object({ name: z.string(), email: z.string().email(), password: z.string().min(6), defaultCurrency: z.string().optional() })) } },
  '/auth/login': { post: { tag: 'Auth', summary: 'Login with email + password', auth: false, body: js(z.object({ email: z.string().email(), password: z.string() })) } },
  '/auth/otp/request': { post: { tag: 'Auth', summary: 'Request phone OTP (printed to server console)', auth: false, body: js(z.object({ phone: z.string() })) } },
  '/auth/otp/verify': { post: { tag: 'Auth', summary: 'Verify OTP (name required for new users → 422 NAME_REQUIRED)', auth: false, body: js(z.object({ phone: z.string(), code: z.string(), name: z.string().optional() })) } },
  '/auth/refresh': { post: { tag: 'Auth', summary: 'Rotate refresh token', auth: false, body: js(z.object({ refreshToken: z.string() })) } },
  '/auth/logout': { post: { tag: 'Auth', summary: 'Revoke refresh token', auth: false, body: js(z.object({ refreshToken: z.string() })) } },
  '/meta/categories': { get: { tag: 'Meta', summary: 'Expense categories (icon + color)', auth: false } },
  '/meta/currencies': { get: { tag: 'Meta', summary: 'Supported currencies + USD rates', auth: false } },
  '/meta/currencies/{code}': { patch: { tag: 'Meta', summary: 'Edit a currency rate', body: js(z.object({ usdRate: z.number() })) } },
  '/me': { get: { tag: 'Me', summary: 'Current user' }, patch: { tag: 'Me', summary: 'Update profile', body: js(z.object({ name: z.string().optional(), defaultCurrency: z.string().optional(), avatarColor: z.string().optional() })) } },
  '/me/password': { post: { tag: 'Me', summary: 'Change / set password', body: js(z.object({ currentPassword: z.string().optional(), newPassword: z.string() })) } },
  '/friends': { get: { tag: 'Friends', summary: 'Friends with balances + overall summary' }, post: { tag: 'Friends', summary: 'Add friend by userId / email / phone (creates guest if unknown)', body: js(personRef) } },
  '/friends/{id}': { get: { tag: 'Friends', summary: 'Friend detail: balances, shared groups, timeline' }, delete: { tag: 'Friends', summary: 'Remove friend (must be settled)' } },
  '/groups': { get: { tag: 'Groups', summary: 'My groups with my balance' }, post: { tag: 'Groups', summary: 'Create group', body: js(z.object({ name: z.string(), type: z.enum(['TRIP', 'HOME', 'COUPLE', 'OTHER']).optional(), simplifyDebts: z.boolean().optional(), defaultCurrency: z.string().optional(), members: z.array(personRef).optional() })) } },
  '/groups/{id}': { get: { tag: 'Groups', summary: 'Group detail: members, balances, suggested transfers, totals' }, patch: { tag: 'Groups', summary: 'Update group settings', body: js(z.object({ name: z.string().optional(), type: z.string().optional(), simplifyDebts: z.boolean().optional() })) }, delete: { tag: 'Groups', summary: 'Delete group (admin)' } },
  '/groups/{id}/timeline': { get: { tag: 'Groups', summary: 'Expenses + payments (paged by limit/offset)' } },
  '/groups/{id}/members': { post: { tag: 'Groups', summary: 'Add member (user, email, phone or guest name)', body: js(personRef) } },
  '/groups/{id}/members/{userId}': { delete: { tag: 'Groups', summary: 'Remove member (must be settled)' } },
  '/groups/{id}/export.csv': { get: { tag: 'Groups', summary: 'Export group as CSV' } },
  '/expenses': { post: { tag: 'Expenses', summary: 'Create expense', body: js(expenseInput) } },
  '/expenses/{id}': { get: { tag: 'Expenses', summary: 'Expense detail + comments' }, put: { tag: 'Expenses', summary: 'Replace expense', body: js(expenseInput) }, delete: { tag: 'Expenses', summary: 'Delete expense' } },
  '/expenses/{id}/receipt': { post: { tag: 'Expenses', summary: 'Upload receipt (multipart "file")', multipart: true }, delete: { tag: 'Expenses', summary: 'Remove receipt' } },
  '/expenses/{id}/comments': { get: { tag: 'Expenses', summary: 'List comments' }, post: { tag: 'Expenses', summary: 'Add comment', body: js(z.object({ body: z.string() })) } },
  '/recurring': { get: { tag: 'Expenses', summary: 'My active recurring expenses' } },
  '/recurring/{id}': { delete: { tag: 'Expenses', summary: 'Stop a recurring expense' } },
  '/settlements': { post: { tag: 'Settle up', summary: 'Record a payment', body: js(z.object({ groupId: z.string().nullable().optional(), fromUserId: z.string(), toUserId: z.string(), amountMinor: z.number().int(), currency: z.string(), method: z.string().optional(), note: z.string().optional() })) } },
  '/settlements/{id}': { get: { tag: 'Settle up', summary: 'Payment detail' }, delete: { tag: 'Settle up', summary: 'Delete payment' } },
  '/activity': { get: { tag: 'Activity', summary: 'Activity feed (limit, before, groupId)' } },
  '/insights': { get: { tag: 'Insights', summary: 'Spending by month and category (months, groupId, currency)' } },
};

const paths: Record<string, Record<string, unknown>> = {};
for (const [p, ops] of Object.entries(routes)) {
  paths[p] = {};
  for (const [method, op] of Object.entries(ops)) {
    const params = [...p.matchAll(/\{(\w+)\}/g)].map((m) => ({ name: m[1], in: 'path', required: true, schema: { type: 'string' } }));
    paths[p][method] = {
      tags: [op.tag],
      summary: op.summary,
      parameters: params,
      ...(op.auth === false ? { security: [] } : {}),
      ...(op.body ? { requestBody: body(op.body) } : {}),
      ...(op.multipart
        ? { requestBody: { content: { 'multipart/form-data': { schema: { type: 'object', properties: { file: { type: 'string', format: 'binary' } } } } } } }
        : {}),
      responses: { '200': { description: 'OK' }, '4XX': { description: 'Error: { error: { code, message, details } }' } },
    };
  }
}

export const openApiSpec = {
  openapi: '3.0.3',
  info: { title: 'Settle Up API', version: '1.0.0', description: 'Local API for the Settle Up expense-splitting app. Money is always in minor units (paise/cents).' },
  servers: [{ url: '/api/v1' }],
  components: { securitySchemes: { bearer: { type: 'http', scheme: 'bearer', bearerFormat: 'JWT' } } },
  security: [{ bearer: [] }],
  paths,
};
