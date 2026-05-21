/**
 * fabric.service.js — Hyperledger Fabric Gateway SDK integration
 *
 * Uses @hyperledger/fabric-gateway (Fabric 2.5 new gateway API).
 * Maintains one gateway connection per org, cached for reuse.
 *
 * Channel selection by classLevel:
 *   1 (HO)        → ch-restricted
 *   2 (OZEL)      → ch-confidential
 *   3 (GIZLI)     → ch-secret
 *   4 (COKGIZLI)  → ch-topsecret
 */

import * as grpc from '@grpc/grpc-js';
import { connect, signers } from '@hyperledger/fabric-gateway';
import { readFileSync, readdirSync } from 'fs';
import { createPrivateKey } from 'crypto';
import { join } from 'path';
import logger from '../utils/logger.js';

const CHAINCODE = process.env.FABRIC_CHAINCODE || 'fileregistry';
const CRYPTO_BASE = process.env.CRYPTO_BASE_PATH || '/home/kaan/bbg677/organizations';

const CHANNELS = {
  1: process.env.FABRIC_CHANNEL_RESTRICTED    || 'ch-restricted',
  2: process.env.FABRIC_CHANNEL_CONFIDENTIAL  || 'ch-confidential',
  3: process.env.FABRIC_CHANNEL_SECRET        || 'ch-secret',
  4: process.env.FABRIC_CHANNEL_TOPSECRET     || 'ch-topsecret',
};

// Use localhost ports for WSL host → container communication
const PEER_ENDPOINTS = {
  Org1MSP: process.env.FABRIC_ORG1_PEER || 'localhost:7051',
  Org2MSP: process.env.FABRIC_ORG2_PEER || 'localhost:8051',
  Org3MSP: process.env.FABRIC_ORG3_PEER || 'localhost:9051',
};

// Cache: mspId → { gateway, client }
const gatewayCache = new Map();

/** Map clearance string to numeric level. */
export function parseClearanceLevel(clearance) {
  const map = { HO: 1, OZEL: 2, GIZLI: 3, COKGIZLI: 4 };
  const level = map[clearance?.toUpperCase()];
  if (!level) throw new Error(`Unknown clearance: ${clearance}`);
  return level;
}

/** Select channel name by classification level. */
export function channelForLevel(classLevel) {
  const ch = CHANNELS[classLevel];
  if (!ch) throw new Error(`No channel for classLevel ${classLevel}`);
  return ch;
}

/** Return org name string (org1/org2/org3) from MSP ID. */
export function orgNameFromMSP(mspId) {
  const map = { Org1MSP: 'org1', Org2MSP: 'org2', Org3MSP: 'org3' };
  return map[mspId] || 'org1';
}

/**
 * Get (or create) a cached Fabric Gateway for the given identity.
 * identity: { mspId, userId, certPem, keyPem }
 */
async function getGateway(identity) {
  const cacheKey = `${identity.mspId}::${identity.userId}`;
  if (gatewayCache.has(cacheKey)) return gatewayCache.get(cacheKey);

  const peerEndpoint = PEER_ENDPOINTS[identity.mspId];
  if (!peerEndpoint) throw new Error(`No peer endpoint for MSP ${identity.mspId}`);

  const tlsCertPath = join(
    CRYPTO_BASE,
    `peerOrganizations/${orgNameFromMSP(identity.mspId)}.bbg677.com`,
    `peers/peer0.${orgNameFromMSP(identity.mspId)}.bbg677.com/tls/ca.crt`
  );
  const tlsCert = readFileSync(tlsCertPath);
  const credentials = grpc.credentials.createSsl(tlsCert);
  const grpcClient = new grpc.Client(peerEndpoint, credentials, {
    'grpc.ssl_target_name_override': `peer0.${orgNameFromMSP(identity.mspId)}.bbg677.com`,
  });

  // Load signing cert and private key from local MSP filesystem
  const orgDomain = `${orgNameFromMSP(identity.mspId)}.bbg677.com`;
  const userHome = join(CRYPTO_BASE, `peerOrganizations/${orgDomain}/users/${identity.userId}@${orgDomain}/msp`);
  const adminHome = join(CRYPTO_BASE, `peerOrganizations/${orgDomain}/users/Admin@${orgDomain}/msp`);
  const mspHome = (() => {
    try { readdirSync(join(userHome, 'signcerts')); return userHome; } catch { return adminHome; }
  })();

  const certPem = readFileSync(join(mspHome, 'signcerts/cert.pem'));
  const keystoreDir = join(mspHome, 'keystore');
  const keyFile = readdirSync(keystoreDir).find(f => f.endsWith('_sk') || f.endsWith('.key'));
  if (!keyFile) throw new Error(`No private key found in ${keystoreDir}`);
  const keyPem = readFileSync(join(keystoreDir, keyFile));

  const certBytes = Buffer.from(certPem);
  const privateKey = createPrivateKey(keyPem);
  const signer = signers.newPrivateKeySigner(privateKey);

  const gateway = connect({
    client: grpcClient,
    identity: { mspId: identity.mspId, credentials: certBytes },
    signer,
  });

  const entry = { gateway, client: grpcClient };
  gatewayCache.set(cacheKey, entry);
  logger.info(`Fabric gateway opened for ${cacheKey}`);
  return entry;
}

/** Get a chaincode Contract for the given identity and classLevel. */
async function getContract(identity, classLevel) {
  const { gateway } = await getGateway(identity);
  const channel = channelForLevel(classLevel);
  const network  = gateway.getNetwork(channel);
  return network.getContract(CHAINCODE);
}

// ── Chaincode functions ──────────────────────────────────────────────────────

export async function registerFile(identity, { fileID, cid, sha256, classLabel, ownerID, timestamp, zkProof, classLevel }) {
  const contract = await getContract(identity, classLevel);
  const result = await contract.submitTransaction(
    'RegisterFile', fileID, cid, sha256, classLabel, ownerID, timestamp, zkProof
  );
  return result.length ? JSON.parse(Buffer.from(result).toString('utf8')) : {};
}

export async function grantAccess(identity, { fileID, granteeID, expiresAt, justification, classLevel }) {
  const contract = await getContract(identity, classLevel);
  await contract.submitTransaction('GrantAccess', fileID, granteeID, expiresAt, justification);
}

export async function revokeAccess(identity, { fileID, granteeID, reason, classLevel }) {
  const contract = await getContract(identity, classLevel);
  await contract.submitTransaction('RevokeAccess', fileID, granteeID, reason);
}

export async function verifyIntegrity(identity, { fileID, providedHash, classLevel }) {
  const contract = await getContract(identity, classLevel);
  const result = await contract.evaluateTransaction('VerifyIntegrity', fileID, providedHash);
  return JSON.parse(Buffer.from(result).toString('utf8'));
}

export async function logAccess(identity, { fileID, accessorID, action, classLevel }) {
  const contract = await getContract(identity, classLevel);
  await contract.submitTransaction('LogAccess', fileID, accessorID, action);
}

export async function queryFilesByOwner(identity, { ownerID, classLevel }) {
  const contract = await getContract(identity, classLevel);
  const result = await contract.evaluateTransaction('QueryFilesByOwner', ownerID);
  return JSON.parse(Buffer.from(result).toString('utf8'));
}

export async function queryAuditTrail(identity, { fileID, classLevel }) {
  const contract = await getContract(identity, classLevel);
  const result = await contract.evaluateTransaction('QueryAuditTrail', fileID);
  return JSON.parse(Buffer.from(result).toString('utf8'));
}

export async function getFile(identity, { fileID, classLevel }) {
  const contract = await getContract(identity, classLevel);
  const result = await contract.evaluateTransaction('GetFile', fileID);
  return JSON.parse(Buffer.from(result).toString('utf8'));
}
