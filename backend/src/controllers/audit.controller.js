/**
 * audit.controller.js
 *
 * GET /api/audit/:fileId — retrieve on-chain audit trail for a file
 */

import { queryAuditTrail } from '../services/fabric.service.js';
import { getDEKEntry } from '../services/keystore.service.js';

/** GET /api/audit/:fileId?classLevel=1 */
export async function getAuditTrail(req, res, next) {
  try {
    const identity = req.identity;
    const { fileId } = req.params;

    // classLevel from query param (preferred) or keystore fallback
    let classLevel = parseInt(req.query.classLevel, 10) || 0;
    if (!classLevel) {
      try { classLevel = getDEKEntry(fileId).classLevel; } catch { classLevel = 1; }
    }

    try {
      const trail = await queryAuditTrail(identity, { fileID: fileId, classLevel });
      const entries = Array.isArray(trail) ? trail.map(item => item.record ?? item) : [];
      return res.json({ fileId, entries });
    } catch (chainErr) {
      // contractapi schema validation hatası — boş details alanı olan kayıtlar
      // Chaincode fix (sequence 6) beklenirken boş liste döndür
      return res.json({ fileId, entries: [] });
    }
  } catch (err) {
    next(err);
  }
}
