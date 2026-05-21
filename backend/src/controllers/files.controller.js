/**
 * files.controller.js
 *
 * GET  /api/files               — dosya listesi (ownerID + classLevel)
 * POST /api/files/upload        — encrypt → IPFS → ZKP → chaincode
 * GET  /api/files/:id/download  — verify → IPFS → HSM → decrypt → stream
 * POST /api/files/:id/grant     — chaincode GrantAccess
 * POST /api/files/:id/revoke    — chaincode RevokeAccess
 * GET  /api/files/:id/verify    — chaincode VerifyIntegrity
 */

import { v4 as uuidv4 } from 'uuid';
import {
  sha256Hex,
  encryptAES256GCM,
  decryptAES256GCM,
  packEncrypted,
  unpackEncrypted,
} from '../services/crypto.service.js';
import { ipfsAdd, ipfsCat } from '../services/ipfs.service.js';
import { generateAndWrapDEK, unwrapDEKForDecrypt } from '../services/hsm.service.js';
import { generateClearanceProof } from '../services/zkp.service.js';
import { storeDEKEntry, getDEKEntry, getAllDEKEntries, storeGrant, getGrantsForGrantee, removeGrant, hasActiveGrant } from '../services/keystore.service.js';
import {
  registerFile,
  grantAccess,
  revokeAccess,
  verifyIntegrity,
  logAccess,
  orgNameFromMSP,
} from '../services/fabric.service.js';
import logger from '../utils/logger.js';

const CLASS_LABELS = {
  1: 'HIZMETE-OZEL',
  2: 'OZEL',
  3: 'GIZLI',
  4: 'COK-GIZLI',
};

/** POST /api/files/upload */
export async function upload(req, res, next) {
  const t0 = Date.now();
  try {
    const identity = req.identity;
    const { classLevel: classLevelStr, ownerID } = req.body;
    const classLevel = parseInt(classLevelStr, 10);

    if (!req.file) return res.status(400).json({ error: 'File required (multipart field: file)' });
    if (!classLevel || classLevel < 1 || classLevel > 4) {
      return res.status(400).json({ error: 'classLevel must be 1-4' });
    }
    if (identity.clearanceLevel < classLevel) {
      return res.status(403).json({
        error: `Insufficient clearance (${identity.clearance}) for classLevel ${classLevel}`,
      });
    }

    const plaintext = req.file.buffer;

    // ownerID must match the authenticated user — prevent identity spoofing
    if (ownerID && ownerID !== identity.userId) {
      return res.status(403).json({ error: 'ownerID must match authenticated userId' });
    }
    const effectiveOwner = identity.userId;

    // 1. Compute SHA-256 of plaintext
    const sha256 = sha256Hex(plaintext);
    // Log only first 8 chars of hash — prevents hash oracle via log access
    logger.info(`Upload: sha256=${sha256.slice(0, 8)}..., size=${plaintext.length}, classLevel=${classLevel}`);

    // 2. Generate + wrap DEK via HSM
    const orgName = orgNameFromMSP(identity.mspId);
    const tempFileID = uuidv4();  // temporary ID for DEK generation
    const wrappedDEK = await generateAndWrapDEK(orgName, tempFileID, classLevel);

    // 3. Briefly unwrap DEK for encryption, then discard raw bytes
    const rawDEK = await unwrapDEKForDecrypt(orgName, tempFileID, wrappedDEK);
    const { ciphertext, iv, authTag } = encryptAES256GCM(plaintext, rawDEK);
    rawDEK.fill(0);  // zero out DEK from memory immediately

    // 4. Pack and upload to private IPFS
    const packed = packEncrypted({ ciphertext, iv, authTag });
    const cid = await ipfsAdd(packed);

    // 5. Generate ZKP clearance proof
    const zkProof = await generateClearanceProof(identity.clearanceLevel, classLevel);

    // 6. Register file on chain
    const classLabel = CLASS_LABELS[classLevel];
    const timestamp = new Date().toISOString();
    const chainResult = await registerFile(identity, {
      fileID: tempFileID,
      cid,
      sha256,
      classLabel,
      ownerID: effectiveOwner,
      timestamp,
      zkProof,
      classLevel,
    });

    // Use the returned fileID or fall back to tempFileID if chaincode doesn't return one
    const resolvedFileID =
      (chainResult && typeof chainResult === 'object' && chainResult.fileID)
        ? chainResult.fileID
        : tempFileID;

    // 7. Store wrappedDEK + CID + sha256 + original filename + owner locally keyed by fileID
    storeDEKEntry(resolvedFileID, { wrappedDEK, orgName, classLevel, cid, sha256, filename: req.file.originalname, ownerID: effectiveOwner });

    const elapsed = Date.now() - t0;
    logger.info(`Upload complete: fileID=${resolvedFileID}, cid=${cid}, elapsed=${elapsed}ms`);

    return res.status(201).json({
      fileID: resolvedFileID,
      cid,
      sha256,
      classLabel,
      classLevel,
      ownerID: effectiveOwner,
      timestamp,
      elapsedMs: elapsed,
    });
  } catch (err) {
    next(err);
  }
}

/** GET /api/files/:id/download */
export async function download(req, res, next) {
  const t0 = Date.now();
  try {
    const identity = req.identity;
    const { id: fileID } = req.params;

    // 1. Load DEK entry to get classLevel + CID (also validates fileID exists)
    const dekEntry = getDEKEntry(fileID);
    const { classLevel, wrappedDEK, orgName, cid, filename } = dekEntry;

    if (!cid) return res.status(500).json({ error: 'CID not available for this file (re-upload required)' });

    // 2. Sahiplik veya aktif grant kontrolü
    const isOwner = !dekEntry.ownerID || dekEntry.ownerID === identity.userId;
    const isGranted = !isOwner && hasActiveGrant(fileID, identity.userId);
    if (!isOwner && !isGranted) {
      return res.status(403).json({ error: 'Erişim yetkiniz yok veya süreniz doldu.' });
    }

    // 3. Clearance check
    if (identity.clearanceLevel < classLevel) {
      await logAccess(identity, {
        fileID,
        accessorID: identity.userId,
        action: 'DENIED',
        classLevel,
      });
      return res.status(403).json({ error: 'Insufficient clearance' });
    }

    // 4. Fetch encrypted content from IPFS
    const packed = await ipfsCat(cid);

    // 5. Unwrap DEK from HSM
    const rawDEK = await unwrapDEKForDecrypt(orgName, fileID, wrappedDEK);

    // 6. Decrypt
    const { ciphertext, iv, authTag } = unpackEncrypted(packed);
    const plaintext = decryptAES256GCM(ciphertext, iv, authTag, rawDEK);
    rawDEK.fill(0);  // zero out DEK immediately

    // 7. Log access (non-fatal — logging failure must not block delivery)
    try {
      await logAccess(identity, {
        fileID,
        accessorID: identity.userId,
        action: 'DOWNLOAD',
        classLevel,
      });
    } catch (logErr) {
      logger.warn(`logAccess failed for ${fileID}: ${logErr.message}`);
    }

    const elapsed = Date.now() - t0;
    logger.info(`Download: fileID=${fileID}, size=${plaintext.length}, elapsed=${elapsed}ms`);

    // Sanitize filename for Content-Disposition — prevent header injection
    const safeFilename = (filename || fileID).replace(/[^\w\-. ]/g, '_');
    res.set('Content-Disposition', `attachment; filename="${safeFilename}"`);
    res.set('Content-Type', 'application/octet-stream');
    res.set('X-BBG677-ClassLevel', classLevel.toString());
    res.set('X-BBG677-ElapsedMs', elapsed.toString());
    return res.send(plaintext);
  } catch (err) {
    next(err);
  }
}

/** POST /api/files/:id/grant */
export async function grant(req, res, next) {
  try {
    const identity = req.identity;
    const { id: fileID } = req.params;
    const { granteeID, expiresAt, justification } = req.body;

    if (!granteeID || !expiresAt || !justification) {
      return res.status(400).json({ error: 'granteeID, expiresAt, justification required' });
    }

    // Normalize datetime-local input ("2026-05-22T01:48") to full RFC3339 ("2026-05-22T01:48:00Z")
    const normalizedExpiresAt = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(expiresAt)
      ? expiresAt + ':00Z'
      : expiresAt;

    const { classLevel } = getDEKEntry(fileID);
    await grantAccess(identity, { fileID, granteeID, expiresAt: normalizedExpiresAt, justification, classLevel });
    storeGrant({ fileID, granteeID, classLevel, ownerID: identity.userId, expiresAt: normalizedExpiresAt });
    logger.info(`Grant: fileID=${fileID}, grantee=${granteeID}, by=${identity.userId}`);
    return res.json({ success: true, fileID, granteeID, expiresAt });
  } catch (err) {
    next(err);
  }
}

/** POST /api/files/:id/revoke */
export async function revoke(req, res, next) {
  try {
    const identity = req.identity;
    const { id: fileID } = req.params;
    const { granteeID, reason } = req.body;

    if (!granteeID || !reason) {
      return res.status(400).json({ error: 'granteeID and reason required' });
    }

    const { classLevel } = getDEKEntry(fileID);
    await revokeAccess(identity, { fileID, granteeID, reason, classLevel });
    removeGrant(fileID, granteeID);
    logger.info(`Revoke: fileID=${fileID}, grantee=${granteeID}, reason=${reason}`);
    return res.json({ success: true, fileID, granteeID });
  } catch (err) {
    next(err);
  }
}

/** GET /api/files — dosya listesi (Fabric chaincode veya local keystore) */
export async function listFiles(req, res, next) {
  try {
    const identity = req.identity;
    const { ownerID, classLevel } = req.query;
    const lvl = parseInt(classLevel, 10) || 1;

    const keystore = getAllDEKEntries();
    const CLASS_LABELS = { 1: 'HIZMETE-OZEL', 2: 'OZEL', 3: 'GIZLI', 4: 'COK-GIZLI' };

    function enrich(record) {
      const entry = keystore[record.fileID];
      return {
        ...record,
        filename: entry?.filename || null,
        sha256: entry?.sha256 || null,
        cid: entry?.cid || null,
      };
    }

    try {
      const { queryFilesByOwner } = await import('../services/fabric.service.js');
      const files = await queryFilesByOwner(identity, { ownerID: ownerID || identity.userId, classLevel: lvl });
      // Flatten {key, record} wrappers from chaincode and enrich with keystore metadata
      const flat = Array.isArray(files) ? files.map(item => enrich(item.record ?? item)) : [];
      return res.json(flat);
    } catch (_fabricErr) {
      // Fallback: return from local keystore, filtered by owner AND level
      const effectiveOwner = ownerID || identity.userId;
      const records = Object.entries(keystore)
        .filter(([, v]) => v.classLevel === lvl && (!v.ownerID || v.ownerID === effectiveOwner))
        .map(([fileID, v]) => ({
          fileID, classLevel: v.classLevel,
          classLabel: CLASS_LABELS[v.classLevel],
          ownerID: effectiveOwner,
          registeredBy: v.orgName,
          registeredAt: v.storedAt,
          timestamp: v.storedAt,
          filename: v.filename || null,
          sha256: v.sha256 || null,
          cid: v.cid || null,
        }));
      return res.json(records);
    }
  } catch (err) {
    next(err);
  }
}

/** GET /api/files/shared — paylaşılan dosyalar (grantee = current user) */
export async function listSharedFiles(req, res, next) {
  try {
    const identity = req.identity;
    const grants = getGrantsForGrantee(identity.userId);
    if (!grants.length) return res.json([]);

    const keystore = getAllDEKEntries();
    const CLASS_LABELS = { 1: 'HIZMETE-OZEL', 2: 'OZEL', 3: 'GIZLI', 4: 'COK-GIZLI' };

    const results = await Promise.allSettled(
      grants.map(async (g) => {
        try {
          const { getFile } = await import('../services/fabric.service.js');
          const record = await getFile(identity, { fileID: g.fileID, classLevel: g.classLevel });
          const entry = keystore[g.fileID];
          return {
            ...record,
            classLevel: g.classLevel,
            classLabel: CLASS_LABELS[g.classLevel],
            filename: entry?.filename || null,
            sha256: entry?.sha256 || null,
            cid: entry?.cid || null,
            sharedBy: g.ownerID,
            expiresAt: g.expiresAt,
          };
        } catch {
          // Chaincode'dan alınamazsa keystore'dan temel bilgi döndür
          const entry = keystore[g.fileID];
          return {
            fileID: g.fileID,
            classLevel: g.classLevel,
            classLabel: CLASS_LABELS[g.classLevel],
            ownerID: g.ownerID,
            registeredAt: entry?.storedAt || g.grantedAt,
            timestamp: entry?.storedAt || g.grantedAt,
            registeredBy: g.ownerID,
            filename: entry?.filename || null,
            sha256: entry?.sha256 || null,
            cid: entry?.cid || null,
            sharedBy: g.ownerID,
            expiresAt: g.expiresAt,
          };
        }
      })
    );

    const files = results.flatMap(r => r.status === 'fulfilled' ? [r.value] : []);
    return res.json(files);
  } catch (err) {
    next(err);
  }
}

/** GET /api/files/:id/verify */
export async function verify(req, res, next) {
  try {
    const identity = req.identity;
    const { id: fileID } = req.params;
    const { hash } = req.query;

    const dekEntry = getDEKEntry(fileID);
    const { classLevel, sha256: storedHash } = dekEntry;

    const providedHash = (hash && hash.trim()) || storedHash;
    if (!providedHash) return res.status(400).json({ error: 'hash query parameter required (or re-upload file)' });

    // Try chaincode verify; fall back to local keystore comparison if chaincode fails
    let match;
    let source = 'blockchain';
    try {
      match = await verifyIntegrity(identity, { fileID, providedHash, classLevel });
    } catch (chainErr) {
      logger.warn(`verifyIntegrity chaincode failed for ${fileID}, falling back to local: ${chainErr.message}`);
      match = !!(storedHash && storedHash.toLowerCase() === providedHash.toLowerCase());
      source = 'local';
    }

    return res.json({ fileID, providedHash, integrityMatch: match, source });
  } catch (err) {
    next(err);
  }
}
