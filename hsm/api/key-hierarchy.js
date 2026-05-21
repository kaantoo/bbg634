"use strict";
/**
 * key-hierarchy.js — 3-Tier Key Hierarchy Manager
 *
 * Manages Root KEK, Org KEKs, and per-file DEK wrapping/unwrapping.
 *
 * Hierarchy:
 *   Root KEK (non-extractable, slot BBG677-ROOT)
 *     ├── Org1 KEK (non-extractable, slot BBG677-ORG1)
 *     ├── Org2 KEK (non-extractable, slot BBG677-ORG2)
 *     └── Org3 KEK (non-extractable, slot BBG677-ORG3)
 *            └── DEK (per-file, generated + wrapped → stored in PDC)
 *
 * FIPS 140-3 Simulation:
 *   L2 (OZEL): Token user-PIN required for all ops
 *   L3 (GIZLI/COKGIZLI): SO-PIN for key creation + audit log written
 */

const { PKCS11Client } = require("./pkcs11-client");
const logger = require("./logger");

const TOKEN_LABELS = {
  root: process.env.HSM_ROOT_TOKEN_LABEL || "BBG677-ROOT",
  org1: process.env.HSM_ORG1_TOKEN_LABEL || "BBG677-ORG1",
  org2: process.env.HSM_ORG2_TOKEN_LABEL || "BBG677-ORG2",
  org3: process.env.HSM_ORG3_TOKEN_LABEL || "BBG677-ORG3",
};

const USER_PINS = {
  root: process.env.HSM_ROOT_USER_PIN || "RootUser1234!",
  org1: process.env.HSM_ORG1_USER_PIN || "Org1User1234!",
  org2: process.env.HSM_ORG2_USER_PIN || "Org2User1234!",
  org3: process.env.HSM_ORG3_USER_PIN || "Org3User1234!",
};

const SO_PINS = {
  root: process.env.HSM_ROOT_SO_PIN || "RootSO1234!",
  org1: process.env.HSM_ORG1_SO_PIN || "Org1SO1234!",
  org2: process.env.HSM_ORG2_SO_PIN || "Org2SO1234!",
  org3: process.env.HSM_ORG3_SO_PIN || "Org3SO1234!",
};

const ROOT_KEK_LABEL = "BBG677-ROOT-KEK";
const ORG_KEK_LABEL  = (org) => `BBG677-${org.toUpperCase()}-KEK`;
const DEK_LABEL      = (fileID) => `BBG677-DEK-${fileID}`;

class KeyHierarchyManager {
  constructor() {
    this.client = new PKCS11Client();
  }

  initialize() { this.client.initialize(); }
  close()      { this.client.close(); }

  /**
   * generateAndWrapDEK(orgName, fileID)
   *
   * 1. Open session on Org KEK token
   * 2. Find the Org KEK handle
   * 3. Generate a fresh AES-256 DEK (session object, non-persistent)
   * 4. Wrap the DEK with the Org KEK (AES-KWP)
   * 5. Destroy the unwrapped DEK immediately
   * 6. Return the wrapped DEK bytes (Base64) for ledger storage
   */
  async generateAndWrapDEK(orgName, fileID) {
    const tokenLabel = TOKEN_LABELS[orgName];
    const userPin    = USER_PINS[orgName];
    if (!tokenLabel) throw new Error(`Unknown org: ${orgName}`);

    const session = this.client.openSession(tokenLabel, userPin);
    try {
      // Find Org KEK
      const orgKekLabel = ORG_KEK_LABEL(orgName);
      const orgKekHandle = this.client.findKeyByLabel(session, orgKekLabel);
      if (!orgKekHandle) throw new Error(`Org KEK '${orgKekLabel}' not found in token '${tokenLabel}'`);

      // Generate a fresh DEK (session object — not persistent on token)
      const dekHandle = this.client.generateAES256(
        session,
        DEK_LABEL(fileID),
        { extractable: false, canWrap: false, token: false }
      );

      // Wrap DEK with Org KEK
      const wrappedDEK = this.client.wrapKey(session, orgKekHandle, dekHandle);

      // Destroy the unwrapped DEK — it now exists only in wrapped form
      this.client.destroyKey(session, dekHandle);

      logger.info(`DEK generated and wrapped for file ${fileID} (org: ${orgName})`);
      return wrappedDEK.toString("base64");
    } finally {
      this.client.closeSession(session);
    }
  }

  /**
   * unwrapDEKForDecrypt(orgName, wrappedDEKBase64)
   *
   * 1. Open session on Org KEK token
   * 2. Find the Org KEK handle
   * 3. Unwrap the DEK inside the HSM (extractable=true for brief export)
   * 4. Extract raw 32-byte key material
   * 5. Destroy the session DEK immediately
   * 6. Return raw key bytes to the caller (API layer stream-encrypts and discards)
   *
   * WARNING: Raw key bytes are in memory briefly. The caller MUST use and
   * discard immediately — never log, store, or persist the raw DEK.
   */
  async unwrapDEKForDecrypt(orgName, wrappedDEKBase64) {
    const tokenLabel = TOKEN_LABELS[orgName];
    const userPin    = USER_PINS[orgName];
    if (!tokenLabel) throw new Error(`Unknown org: ${orgName}`);

    const wrappedDEKBuf = Buffer.from(wrappedDEKBase64, "base64");

    const session = this.client.openSession(tokenLabel, userPin);
    try {
      const orgKekLabel = ORG_KEK_LABEL(orgName);
      const orgKekHandle = this.client.findKeyByLabel(session, orgKekLabel);
      if (!orgKekHandle) throw new Error(`Org KEK '${orgKekLabel}' not found`);

      // Unwrap DEK inside HSM (extractable=true for one-time export)
      const dekHandle = this.client.unwrapKey(session, orgKekHandle, wrappedDEKBuf, { extractable: true });

      // Extract raw bytes
      const rawDEK = this.client.extractKeyValue(session, dekHandle);

      // Immediately destroy the session key object
      this.client.destroyKey(session, dekHandle);

      logger.info(`DEK unwrapped for org ${orgName} (key bytes delivered, session key destroyed)`);
      return Buffer.from(rawDEK);
    } finally {
      this.client.closeSession(session);
    }
  }

  /** Health check: verify all 4 tokens are accessible. */
  async healthCheck() {
    const results = {};
    for (const [name, label] of Object.entries(TOKEN_LABELS)) {
      try {
        const slotId = this.client.findSlotByLabel(label);
        results[name] = slotId !== null ? "ok" : "token-not-found";
      } catch (e) {
        results[name] = `error: ${e.message}`;
      }
    }
    return results;
  }
}

module.exports = { KeyHierarchyManager };
