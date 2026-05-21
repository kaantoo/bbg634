import { Router } from 'express';
import multer from 'multer';
import { requireAuth } from '../middleware/auth.middleware.js';
import { upload, download, grant, revoke, verify, listFiles, listSharedFiles } from '../controllers/files.controller.js';

const storage = multer.memoryStorage();
const upload_mw = multer({ storage, limits: { fileSize: 500 * 1024 * 1024 } }); // 500 MB

export default Router()
  .get('/', requireAuth, listFiles)                               // GET /api/files
  .get('/shared', requireAuth, listSharedFiles)                   // GET /api/files/shared
  .post('/upload', requireAuth, upload_mw.single('file'), upload)
  .get('/:id/download', requireAuth, download)
  .post('/:id/grant', requireAuth, grant)
  .post('/:id/revoke', requireAuth, revoke)
  .get('/:id/verify', requireAuth, verify);
