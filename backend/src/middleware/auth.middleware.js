/**
 * auth.middleware.js
 *
 * In PoC: expects header X-Identity containing JSON:
 *   { mspId: "Org1MSP", userId: "user1", clearance: "GIZLI" }
 *
 * Production: parse the X.509 client certificate from mutual TLS and
 * extract the clearance attribute from the Fabric CA OID extension.
 */
import { parseClearanceLevel } from '../services/fabric.service.js';
import logger from '../utils/logger.js';

export function requireAuth(req, res, next) {
  try {
    const identityHeader = req.headers['x-identity'];
    if (!identityHeader) {
      return res.status(401).json({ error: 'X-Identity header required' });
    }
    const identity = JSON.parse(identityHeader);
    if (!identity.mspId || !identity.userId || !identity.clearance) {
      return res.status(401).json({ error: 'X-Identity must contain mspId, userId, clearance' });
    }
    identity.clearanceLevel = parseClearanceLevel(identity.clearance);
    req.identity = identity;
    next();
  } catch (err) {
    logger.error(`Auth error: ${err.message}`);
    res.status(401).json({ error: 'Invalid identity header' });
  }
}
