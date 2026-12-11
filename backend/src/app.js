import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import { ZodError } from 'zod';
import multer from 'multer';
import { config } from './config.js';
import { HttpError } from './lib/http.js';
import publicRoutes from './routes/public.js';
import authRoutes from './routes/auth.js';
import meRoutes from './routes/me.js';
import profileRoutes from './routes/profiles.js';
import interestRoutes from './routes/interests.js';
import adminRoutes from './routes/admin.js';
import paymentRoutes from './routes/payments.js';
import walletRoutes from './routes/wallet.js';
import callRoutes from './routes/calls.js';
import chatRoutes from './routes/chats.js';
import perkRoutes from './routes/perks.js';
import safetyRoutes from './routes/safety.js';
import { photos as photoRoutes, images as imageRoutes } from './routes/media.js';

export function createApp() {
  const app = express();
  app.set('trust proxy', 1);
  app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
  app.use(cors({ origin: config.corsOrigins.includes('*') ? true : config.corsOrigins }));
  app.use(express.json({ limit: '100kb' }));

  app.get('/api/health', (_req, res) => res.json({ ok: true }));
  app.use('/uploads', express.static(config.uploadDir, { maxAge: '7d' }));
  app.use('/', publicRoutes); // public web pages, e.g. /delete-account
  app.use('/api/auth', authRoutes);
  app.use('/api/me', meRoutes);
  app.use('/api/me', photoRoutes);
  app.use('/api/images', imageRoutes);
  app.use('/api/profiles', profileRoutes);
  app.use('/api/interests', interestRoutes);
  app.use('/api/admin', adminRoutes);
  app.use('/api/payments', paymentRoutes);
  app.use('/api/wallet', walletRoutes);
  app.use('/api/calls', callRoutes);
  app.use('/api/chats', chatRoutes);
  app.use('/api', perkRoutes);
  app.use('/api', safetyRoutes);

  app.use((_req, _res, next) => next(new HttpError(404, 'Not found')));

  // eslint-disable-next-line no-unused-vars
  app.use((err, _req, res, _next) => {
    if (err instanceof ZodError) {
      return res.status(400).json({
        error: 'Please check the highlighted fields',
        fields: Object.fromEntries(err.issues.map((i) => [i.path.join('.') || 'body', i.message])),
      });
    }
    if (err instanceof multer.MulterError) {
      const msg = err.code === 'LIMIT_FILE_SIZE' ? 'Photo must be under 5 MB' : err.message;
      return res.status(400).json({ error: msg });
    }
    if (err instanceof HttpError) return res.status(err.status).json({ error: err.message });
    console.error(err);
    res.status(500).json({ error: 'Something went wrong' });
  });

  return app;
}
