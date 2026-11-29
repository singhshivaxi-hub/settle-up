/** Creates a fresh `settleup_test` database, runs migrations and seeds reference data. */
import path from 'node:path';
import { Client } from 'pg';

export default async function setup() {
  const url = process.env.TEST_DATABASE_URL ?? 'postgresql://settleup:settleup@localhost:5433/settleup_test';
  const admin = new Client({ connectionString: url.replace(/\/[^/?]+(\?|$)/, '/postgres$1') });
  await admin.connect();
  await admin.query('DROP DATABASE IF EXISTS settleup_test WITH (FORCE)');
  await admin.query('CREATE DATABASE settleup_test');
  await admin.end();

  process.env.DATABASE_URL = url;
  const { drizzle } = await import('drizzle-orm/node-postgres');
  const { migrate } = await import('drizzle-orm/node-postgres/migrator');
  const { Pool } = await import('pg');
  const pool = new Pool({ connectionString: url });
  await migrate(drizzle(pool), { migrationsFolder: path.resolve(__dirname, '../drizzle') });
  await pool.end();

  const { seedReference } = await import('../src/db/seed');
  await seedReference();
  const { pool: appPool } = await import('../src/db/client');
  await appPool.end();
}
