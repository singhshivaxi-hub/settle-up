/** Drops and recreates the public schema. Local development only. */
import { pool } from './client';

async function main() {
  if (process.env.NODE_ENV === 'production') throw new Error('Refusing to reset in production');
  await pool.query('DROP SCHEMA IF EXISTS public CASCADE; DROP SCHEMA IF EXISTS drizzle CASCADE; CREATE SCHEMA public;');
  console.log('✓ database reset');
  await pool.end();
}

main().catch(async (e) => {
  console.error(e);
  await pool.end();
  process.exit(1);
});
