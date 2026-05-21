import { Router } from 'express';
import { requireAuth } from '../middleware/auth.middleware.js';
import { getAuditTrail } from '../controllers/audit.controller.js';

export default Router()
  .get('/:fileId', requireAuth, getAuditTrail);
