import os from 'node:os';
import { createApp } from './app';
import { config } from './config';
import { pool } from './db/client';
import { startRecurringJob } from './jobs/recurring';

function lanAddresses(): string[] {
  return Object.values(os.networkInterfaces())
    .flat()
    .filter((i): i is os.NetworkInterfaceInfo => !!i && i.family === 'IPv4' && !i.internal)
    .map((i) => i.address);
}

async function main() {
  await pool.query('SELECT 1'); // fail fast if Postgres isn't up
  const app = createApp();
  app.listen(config.port, config.host, () => {
    console.log(`\n  Settle Up API running`);
    console.log(`  ➜ Local:            http://localhost:${config.port}`);
    console.log(`  ➜ Android emulator: http://10.0.2.2:${config.port}`);
    for (const ip of lanAddresses()) console.log(`  ➜ Phone on Wi-Fi:   http://${ip}:${config.port}`);
    console.log(`  ➜ API docs:         http://localhost:${config.port}/docs\n`);
  });
  startRecurringJob();
}

main().catch((e) => {
  console.error('\n✗ Failed to start. Is Postgres running?  →  docker compose up -d postgres\n');
  console.error(e);
  process.exit(1);
});
