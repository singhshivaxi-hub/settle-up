import type { z } from 'zod';
import { AppError } from './errors';

/** Parse input with a zod schema; throws a 400 with field-level details on failure. */
export function parse<T extends z.ZodType>(schema: T, data: unknown): z.infer<T> {
  const r = schema.safeParse(data);
  if (!r.success) {
    const details = r.error.issues.map((i) => ({ path: i.path.join('.'), message: i.message }));
    const first = details[0];
    throw new AppError(400, first ? `${first.path || 'input'}: ${first.message}` : 'Invalid input', 'VALIDATION_ERROR', details);
  }
  return r.data;
}
