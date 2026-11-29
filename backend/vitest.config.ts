import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    globalSetup: ['./tests/global-setup.ts'],
    env: {
      NODE_ENV: 'test',
      DATABASE_URL: process.env.TEST_DATABASE_URL ?? 'postgresql://settleup:settleup@localhost:5433/settleup_test',
      UPLOAD_DIR: 'uploads-test',
    },
    fileParallelism: false,
    testTimeout: 20000,
  },
});
