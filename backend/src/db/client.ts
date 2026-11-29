import { drizzle } from 'drizzle-orm/node-postgres';
import { Pool } from 'pg';
import { config } from '../config';
import * as schema from './schema';

export const pool = new Pool({ connectionString: config.databaseUrl, max: 10 });
export const db = drizzle(pool, { schema });

export type DB = typeof db;
/** A transaction handle has the same query API as `db`. */
export type Tx = Parameters<Parameters<DB['transaction']>[0]>[0];
export type DbOrTx = DB | Tx;
