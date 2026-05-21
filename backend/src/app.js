import express from 'express';
import { readFileSync } from 'fs';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';
import yaml from 'js-yaml';
import swaggerUi from 'swagger-ui-express';

import authRoutes  from './routes/auth.routes.js';
import filesRoutes from './routes/files.routes.js';
import auditRoutes from './routes/audit.routes.js';
import { errorMiddleware } from './middleware/error.middleware.js';
import logger from './utils/logger.js';

const __dirname = dirname(fileURLToPath(import.meta.url));
const app = express();

// Body size limits — prevent JSON/body DoS
app.use(express.json({ limit: '2mb' }));
app.use(express.urlencoded({ extended: false, limit: '2mb' }));

// Security headers
app.use((_req, res, next) => {
  res.set('X-Content-Type-Options', 'nosniff');
  res.set('X-Frame-Options', 'DENY');
  res.set('X-XSS-Protection', '1; mode=block');
  res.set('Referrer-Policy', 'no-referrer');
  res.set('Cache-Control', 'no-store');
  res.removeHeader('X-Powered-By');
  next();
});

// CORS — restrict to known internal origins
app.use((req, res, next) => {
  const ALLOWED = (process.env.ALLOWED_ORIGINS || 'http://localhost:5173,http://localhost:8888').split(',');
  const origin = req.headers.origin;
  if (origin && ALLOWED.includes(origin)) {
    res.set('Access-Control-Allow-Origin', origin);
    res.set('Access-Control-Allow-Methods', 'GET,POST');
    res.set('Access-Control-Allow-Headers', 'Content-Type,X-Identity');
    res.set('Vary', 'Origin');
  }
  if (req.method === 'OPTIONS') return res.sendStatus(204);
  next();
});

// Request logging (mask sensitive fields)
app.use((req, _res, next) => {
  logger.info(`${req.method} ${req.path} — ${req.ip}`);
  next();
});

// OpenAPI docs
const openapiDoc = yaml.load(readFileSync(join(__dirname, 'config', 'openapi.yaml'), 'utf8'));
app.use('/api/docs', swaggerUi.serve, swaggerUi.setup(openapiDoc));

// Routes
app.use('/api/auth',  authRoutes);
app.use('/api/files', filesRoutes);
app.use('/api/audit', auditRoutes);

// Health
app.get('/health', (_req, res) => res.json({ status: 'ok', service: 'bbg677-backend' }));

// Error handler (must be last)
app.use(errorMiddleware);

export default app;
