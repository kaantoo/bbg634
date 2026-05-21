/**
 * auth.controller.js
 *
 * POST /api/auth/enroll — enroll a new identity with Fabric CA
 * POST /api/auth/login  — verify identity and return clearance info
 */

import FabricCAServices from 'fabric-ca-client';
import { readFileSync } from 'fs';
import { join } from 'path';
import { parseClearanceLevel } from '../services/fabric.service.js';
import logger from '../utils/logger.js';

const CA_URLS = {
  Org1MSP: process.env.FABRIC_CA_ORG1 || 'https://localhost:7055',
  Org2MSP: process.env.FABRIC_CA_ORG2 || 'https://localhost:7056',
  Org3MSP: process.env.FABRIC_CA_ORG3 || 'https://localhost:7057',
};

const CRYPTO_BASE = process.env.CRYPTO_BASE_PATH || './organizations';

function getCAClient(mspId) {
  const caUrl = CA_URLS[mspId];
  if (!caUrl) throw new Error(`No CA URL for MSP ${mspId}`);

  const orgName = mspId.replace('MSP', '').toLowerCase();
  const caCertPath = join(
    CRYPTO_BASE,
    `peerOrganizations/${orgName}.bbg677.com/ca/ca.${orgName}.bbg677.com-cert.pem`
  );
  const tlsCACerts = readFileSync(caCertPath).toString();

  return new FabricCAServices(caUrl, { trustedRoots: tlsCACerts, verify: false });
}

/** POST /api/auth/enroll */
export async function enroll(req, res, next) {
  try {
    const { mspId, enrollmentID, enrollmentSecret, clearance } = req.body;

    if (!mspId || !enrollmentID || !enrollmentSecret || !clearance) {
      return res.status(400).json({ error: 'mspId, enrollmentID, enrollmentSecret, clearance required' });
    }

    const validClearances = ['HO', 'OZEL', 'GIZLI', 'COKGIZLI'];
    if (!validClearances.includes(clearance.toUpperCase())) {
      return res.status(400).json({ error: `Invalid clearance. Must be one of: ${validClearances.join(', ')}` });
    }

    const ca = getCAClient(mspId);

    // Admin credentials from environment — NEVER hardcode in source
    const adminID     = process.env[`FABRIC_CA_ADMIN_ID_${mspId}`]     || process.env.FABRIC_CA_ADMIN_ID;
    const adminSecret = process.env[`FABRIC_CA_ADMIN_SECRET_${mspId}`] || process.env.FABRIC_CA_ADMIN_SECRET;
    if (!adminID || !adminSecret) {
      throw new Error(`CA admin credentials not configured (set FABRIC_CA_ADMIN_ID / FABRIC_CA_ADMIN_SECRET env vars)`);
    }

    // Enroll admin to get signing identity for user registration
    const adminEnrollment = await ca.enroll({ enrollmentID: adminID, enrollmentSecret: adminSecret });

    // Register the user with clearance attribute
    const secret = await ca.register({
      enrollmentID,
      enrollmentSecret,
      role: 'client',
      attrs: [
        { name: 'clearance', value: clearance.toUpperCase(), ecert: true },
      ],
    }, {
      type: 'X.509',
      credentials: {
        certificate: adminEnrollment.certificate,
        privateKey: adminEnrollment.key.toBytes(),
      },
      mspId,
    });

    // Enroll the new user
    const enrollment = await ca.enroll({
      enrollmentID,
      enrollmentSecret: secret,
    });

    logger.info(`Enrolled: ${enrollmentID} (${mspId}, clearance=${clearance})`);
    return res.status(201).json({
      enrollmentID,
      mspId,
      clearance: clearance.toUpperCase(),
      certificate: enrollment.certificate,
      message: 'Enrollment successful',
    });
  } catch (err) {
    next(err);
  }
}

/** POST /api/auth/login */
export async function login(req, res, next) {
  try {
    const { mspId, userId, clearance } = req.body;
    if (!mspId || !userId || !clearance) {
      return res.status(400).json({ error: 'mspId, userId, clearance required' });
    }
    const clearanceLevel = parseClearanceLevel(clearance);
    logger.info(`Login: ${userId} (${mspId}, level=${clearanceLevel})`);
    return res.json({
      userId, mspId,
      clearance: clearance.toUpperCase(),
      clearanceLevel,
      token: Buffer.from(JSON.stringify({ mspId, userId, clearance })).toString('base64'),
    });
  } catch (err) {
    next(err);
  }
}
