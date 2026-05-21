/**
 * keystore.service.js — Local wrapped-DEK store
 *
 * Maps fileID → { wrappedDEK, orgName, classLevel } in a JSON file.
 * In production this would be in the Fabric PDC (chaincode transient data).
 * For PoC: simple persistent JSON file at ./key-store/dek-store.json
 */

import { readFileSync, writeFileSync, existsSync, mkdirSync, renameSync } from 'fs';
import { join } from 'path';

const STORE_DIR  = './key-store';
const STORE_FILE = join(STORE_DIR, 'dek-store.json');
const STORE_TMP  = join(STORE_DIR, 'dek-store.tmp.json');

// In-memory write lock — prevents concurrent writes corrupting the JSON file
let writeLock = Promise.resolve();

function loadStore() {
  if (!existsSync(STORE_DIR)) mkdirSync(STORE_DIR, { recursive: true });
  if (!existsSync(STORE_FILE)) return {};
  return JSON.parse(readFileSync(STORE_FILE, 'utf8'));
}

// Atomic write: write to .tmp then rename — prevents partial-write corruption
function saveStoreAtomic(store) {
  const content = JSON.stringify(store, null, 2);
  writeFileSync(STORE_TMP, content, 'utf8');
  renameSync(STORE_TMP, STORE_FILE);  // atomic on POSIX, best-effort on Windows
}

export function storeDEKEntry(fileID, { wrappedDEK, orgName, classLevel, cid, filename, sha256, ownerID }) {
  writeLock = writeLock.then(() => {
    const store = loadStore();
    store[fileID] = { wrappedDEK, orgName, classLevel, cid, filename, sha256, ownerID, storedAt: new Date().toISOString() };
    saveStoreAtomic(store);
  });
  return writeLock;
}

export function getDEKEntry(fileID) {
  const store = loadStore();
  const entry = store[fileID];
  if (!entry) throw new Error(`No DEK entry found for fileID ${fileID}`);
  return entry;
}

export function getAllDEKEntries() {
  return loadStore();
}

// ── Grant store — tracks which files have been shared with whom ───────────────

const GRANT_FILE = join(STORE_DIR, 'grant-store.json');

function loadGrants() {
  if (!existsSync(STORE_DIR)) mkdirSync(STORE_DIR, { recursive: true });
  if (!existsSync(GRANT_FILE)) return [];
  return JSON.parse(readFileSync(GRANT_FILE, 'utf8'));
}

function saveGrants(grants) {
  const tmp = join(STORE_DIR, 'grant-store.tmp.json');
  writeFileSync(tmp, JSON.stringify(grants, null, 2), 'utf8');
  renameSync(tmp, GRANT_FILE);
}

export function storeGrant({ fileID, granteeID, classLevel, ownerID, expiresAt }) {
  writeLock = writeLock.then(() => {
    const grants = loadGrants();
    grants.push({ fileID, granteeID, classLevel, ownerID, expiresAt, grantedAt: new Date().toISOString() });
    saveGrants(grants);
  });
  return writeLock;
}

export function getGrantsForGrantee(granteeID) {
  return loadGrants().filter(g => g.granteeID === granteeID);
}

export function removeGrant(fileID, granteeID) {
  writeLock = writeLock.then(() => {
    const grants = loadGrants().filter(
      g => !(g.fileID === fileID && g.granteeID === granteeID)
    );
    saveGrants(grants);
  });
  return writeLock;
}

export function hasActiveGrant(fileID, granteeID) {
  const now = new Date();
  return loadGrants().some(
    g => g.fileID === fileID &&
         g.granteeID === granteeID &&
         (!g.expiresAt || new Date(g.expiresAt) > now)
  );
}
