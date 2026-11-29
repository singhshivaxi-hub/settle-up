import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import morgan from 'morgan';
import swaggerUi from 'swagger-ui-express';
import { config } from './config';
import { requireAuth } from './middleware/auth';
import { errorHandler, notFoundHandler } from './middleware/error';
import { openApiSpec } from './openapi';
import { router as authRouter } from './modules/auth/auth.routes';
import { router as meRouter } from './modules/me/me.routes';
import { router as friendsRouter } from './modules/friends/friends.routes';
import { router as groupsRouter } from './modules/groups/groups.routes';
import { router as expensesRouter, recurringRouter } from './modules/expenses/expenses.routes';
import { router as settlementsRouter } from './modules/settlements/settlements.routes';
import { router as activityRouter } from './modules/activity/activity.routes';
import { router as insightsRouter } from './modules/insights/insights.routes';
import { router as metaRouter } from './modules/meta/meta.routes';

export function createApp() {
  const app = express();
  app.disable('x-powered-by');
  app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
  app.use(cors({ origin: config.corsOrigins.includes('*') ? true : config.corsOrigins }));
  app.use(express.json({ limit: '1mb' }));
  if (!config.isTest) app.use(morgan('dev'));

  app.get('/health', (_req, res) => {
    res.json({ ok: true, time: new Date().toISOString() });
  });
  app.use('/uploads', express.static(config.uploadDir, { maxAge: '7d' }));
  app.use('/docs', swaggerUi.serve, swaggerUi.setup(openApiSpec, { customSiteTitle: 'Settle Up API' }));
  app.get('/openapi.json', (_req, res) => {
    res.json(openApiSpec);
  });

  const api = express.Router();
  api.use('/auth', authRouter);
  api.use('/meta', metaRouter);
  api.use(requireAuth);
  api.use('/me', meRouter);
  api.use('/friends', friendsRouter);
  api.use('/groups', groupsRouter);
  api.use('/expenses', expensesRouter);
  api.use('/recurring', recurringRouter);
  api.use('/settlements', settlementsRouter);
  api.use('/activity', activityRouter);
  api.use('/insights', insightsRouter);
  app.use('/api/v1', api);

  app.use(notFoundHandler);
  app.use(errorHandler);
  return app;
}
