/**
 * hsm.service.js — Gömülü DEK yönetimi (PoC — Node.js crypto)
 *
 * Dış HSM servisi yerine Node.js crypto kullanır.
 * Üretimde: pkcs11js + SoftHSM2 / donanım HSM.
 */

import { createCipheriv, createDecipheriv, randomBytes, scryptSync } from 'crypto';
import logger from '../utils/logger.js';

// Org KEK'leri (üretimde SoftHSM içinde, asla dışarı çıkmaz)
const ORG_KEKS = {
  org1: scryptSync('BBG677-ORG1-KEK-SECRET', 'org1-salt', 32),
  org2: scryptSync('BBG677-ORG2-KEK-SECRET', 'org2-salt', 32),
  org3: scryptSync('BBG677-ORG3-KEK-SECRET', 'org3-salt', 32),
};

function wrapKey(orgName, rawDEK) {
  const kek = ORG_KEKS[orgName];
  if (!kek) throw new Error(`Unknown org: ${orgName}`);
  const iv     = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', kek, iv);
  const ct     = Buffer.concat([cipher.update(rawDEK), cipher.final()]);
  const tag    = cipher.getAuthTag();
  return Buffer.concat([iv, tag, ct]).toString('base64');
}

function unwrapKey(orgName, wrappedBase64) {
  const kek     = ORG_KEKS[orgName];
  if (!kek) throw new Error(`Unknown org: ${orgName}`);
  const buf     = Buffer.from(wrappedBase64, 'base64');
  const iv      = buf.subarray(0, 12);
  const tag     = buf.subarray(12, 28);
  const ct      = buf.subarray(28);
  const dec     = createDecipheriv('aes-256-gcm', kek, iv);
  dec.setAuthTag(tag);
  return Buffer.concat([dec.update(ct), dec.final()]);
}

export async function generateAndWrapDEK(orgName, _fileID, _classLevel) {
  const org    = orgName.toLowerCase();
  const rawDEK = randomBytes(32);
  const wrapped = wrapKey(org, rawDEK);
  rawDEK.fill(0);
  logger.info(`DEK generated (org: ${orgName})`);
  return wrapped;
}

export async function unwrapDEKForDecrypt(orgName, _fileID, wrappedDEKBase64) {
  const org    = orgName.toLowerCase();
  const rawDEK = unwrapKey(org, wrappedDEKBase64);
  logger.info(`DEK unwrapped (org: ${orgName})`);
  return rawDEK;
}
