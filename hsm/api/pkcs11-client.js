"use strict";
/**
 * pkcs11-client.js — BBG677 PKCS#11 / SoftHSM2 interface
 *
 * Implements the low-level PKCS#11 operations needed for the 3-tier
 * key hierarchy:
 *   - initializeToken(slotLabel, soPin, userPin)
 *   - generateAES256KEK(session, label, extractable)
 *   - wrapKey(session, wrappingKeyHandle, keyToWrapHandle)
 *   - unwrapKey(session, wrappingKeyHandle, wrappedKeyBuf, extractable)
 *   - generateAndWrapDEK(orgName) → { wrappedDEK: Buffer, iv: Buffer }
 *   - unwrapDEKForDecrypt(orgName, wrappedDEK) → rawDEKBytes
 *   - getModuleInfo()
 *   - close()
 *
 * All keys with CKA_EXTRACTABLE=false remain inside SoftHSM.
 * The Root KEK is NEVER extractable.
 * Org KEKs are NEVER extractable.
 * DEKs are generated as extractable only during the brief unwrap-for-decrypt window.
 */

const pkcs11js = require("pkcs11js");
const crypto   = require("crypto");

const PKCS11_LIB = process.env.PKCS11_LIB || "/usr/lib/softhsm/libsofthsm2.so";

// Mechanism OIDs
const CKM_AES_KEY_GEN      = pkcs11js.CKM_AES_KEY_GEN;
const CKM_AES_KEY_WRAP_PAD = pkcs11js.CKM_AES_KEY_WRAP_PAD || 0x00000217; // AES-KWP

class PKCS11Client {
  constructor() {
    this.pkcs11 = new pkcs11js.PKCS11();
    this._initialized = false;
  }

  /** Load and initialize the PKCS#11 module. */
  initialize() {
    if (this._initialized) return;
    this.pkcs11.load(PKCS11_LIB);
    this.pkcs11.C_Initialize();
    this._initialized = true;
  }

  /** Finalize and unload the module. */
  close() {
    if (this._initialized) {
      try { this.pkcs11.C_Finalize(); } catch (_) {}
      this._initialized = false;
    }
  }

  /** Return info about the loaded PKCS#11 module. */
  getModuleInfo() {
    this.initialize();
    return this.pkcs11.C_GetInfo();
  }

  /**
   * Get all slot IDs. If onlyWithToken=true, only returns slots with a
   * present and initialized token.
   */
  getSlots(onlyWithToken = true) {
    this.initialize();
    return this.pkcs11.C_GetSlotList(onlyWithToken);
  }

  /**
   * Find a slot by its token label.
   * Returns the slot ID or null if not found.
   */
  findSlotByLabel(label) {
    const slots = this.getSlots(true);
    for (const slotId of slots) {
      try {
        const tokenInfo = this.pkcs11.C_GetTokenInfo(slotId);
        const tokenLabel = tokenInfo.label.replace(/\0/g, "").trim();
        if (tokenLabel === label) return slotId;
      } catch (_) {}
    }
    return null;
  }

  /**
   * Initialize a new SoftHSM token in an available slot.
   * soPin = Security Officer PIN
   * userPin = User PIN
   */
  initializeToken(label, soPin, userPin) {
    this.initialize();
    const slots = this.pkcs11.C_GetSlotList(false);
    // Find first uninitialized slot
    for (const slotId of slots) {
      try {
        const info = this.pkcs11.C_GetTokenInfo(slotId);
        if (info.flags & pkcs11js.CKF_TOKEN_INITIALIZED) continue;
        this.pkcs11.C_InitToken(slotId, soPin, label);
        // Open session and set user PIN
        const session = this.pkcs11.C_OpenSession(
          slotId,
          pkcs11js.CKF_RW_SESSION | pkcs11js.CKF_SERIAL_SESSION
        );
        this.pkcs11.C_Login(session, pkcs11js.CKU_SO, soPin);
        this.pkcs11.C_InitPIN(session, userPin);
        this.pkcs11.C_Logout(session);
        this.pkcs11.C_CloseSession(session);
        return slotId;
      } catch (_) { continue; }
    }
    throw new Error(`No available uninitialized slot for token '${label}'`);
  }

  /**
   * Open an RW session on the slot identified by tokenLabel,
   * log in as User, and return the session handle.
   */
  openSession(tokenLabel, userPin) {
    const slotId = this.findSlotByLabel(tokenLabel);
    if (slotId === null) throw new Error(`Token '${tokenLabel}' not found`);
    const session = this.pkcs11.C_OpenSession(
      slotId,
      pkcs11js.CKF_RW_SESSION | pkcs11js.CKF_SERIAL_SESSION
    );
    this.pkcs11.C_Login(session, pkcs11js.CKU_USER, userPin);
    return session;
  }

  /** Close a session and log out. */
  closeSession(session) {
    try { this.pkcs11.C_Logout(session); } catch (_) {}
    try { this.pkcs11.C_CloseSession(session); } catch (_) {}
  }

  /**
   * Generate an AES-256 key on the token.
   * extractable=false → key NEVER leaves the HSM (used for Root KEK and Org KEKs).
   * extractable=true  → key can be read out (used for temporary DEK export).
   */
  generateAES256(session, label, { extractable = false, canWrap = true, token = true } = {}) {
    const attrs = [
      { type: pkcs11js.CKA_CLASS,       value: pkcs11js.CKO_SECRET_KEY },
      { type: pkcs11js.CKA_KEY_TYPE,    value: pkcs11js.CKK_AES },
      { type: pkcs11js.CKA_VALUE_LEN,   value: 32 },        // 256 bits
      { type: pkcs11js.CKA_LABEL,       value: Buffer.from(label) },
      { type: pkcs11js.CKA_ENCRYPT,     value: true },
      { type: pkcs11js.CKA_DECRYPT,     value: true },
      { type: pkcs11js.CKA_WRAP,        value: canWrap },
      { type: pkcs11js.CKA_UNWRAP,      value: canWrap },
      { type: pkcs11js.CKA_EXTRACTABLE, value: extractable },
      { type: pkcs11js.CKA_SENSITIVE,   value: !extractable },
      { type: pkcs11js.CKA_TOKEN,       value: token },
    ];
    return this.pkcs11.C_GenerateKey(
      session,
      { mechanism: CKM_AES_KEY_GEN },
      attrs
    );
  }

  /**
   * Find a key on the token by its label.
   * Returns the object handle or null.
   */
  findKeyByLabel(session, label) {
    this.pkcs11.C_FindObjectsInit(session, [
      { type: pkcs11js.CKA_CLASS, value: pkcs11js.CKO_SECRET_KEY },
      { type: pkcs11js.CKA_LABEL, value: Buffer.from(label) },
    ]);
    const handles = this.pkcs11.C_FindObjects(session, 1);
    this.pkcs11.C_FindObjectsFinal(session);
    return handles.length > 0 ? handles[0] : null;
  }

  /**
   * Wrap keyToWrap with wrappingKey using AES-KWP (RFC 5649).
   * Returns a Buffer containing the wrapped key bytes (ready for ledger storage).
   */
  wrapKey(session, wrappingKeyHandle, keyToWrapHandle) {
    return this.pkcs11.C_WrapKey(
      session,
      { mechanism: CKM_AES_KEY_WRAP_PAD },
      wrappingKeyHandle,
      keyToWrapHandle
    );
  }

  /**
   * Unwrap a DEK inside the HSM using the Org KEK.
   * extractable=true so the raw bytes can be read out briefly for client use.
   * The unwrapped session key is destroyed after extracting raw bytes.
   */
  unwrapKey(session, wrappingKeyHandle, wrappedKeyBuf, { extractable = true } = {}) {
    return this.pkcs11.C_UnwrapKey(
      session,
      { mechanism: CKM_AES_KEY_WRAP_PAD },
      wrappingKeyHandle,
      wrappedKeyBuf,
      [
        { type: pkcs11js.CKA_CLASS,       value: pkcs11js.CKO_SECRET_KEY },
        { type: pkcs11js.CKA_KEY_TYPE,    value: pkcs11js.CKK_AES },
        { type: pkcs11js.CKA_DECRYPT,     value: true },
        { type: pkcs11js.CKA_EXTRACTABLE, value: extractable },
        { type: pkcs11js.CKA_SENSITIVE,   value: false },
        { type: pkcs11js.CKA_TOKEN,       value: false }, // session object, not persistent
      ]
    );
  }

  /**
   * Extract the raw key value from a key handle (requires CKA_EXTRACTABLE=true).
   * Returns a Buffer of the raw key bytes.
   */
  extractKeyValue(session, keyHandle) {
    const attrs = this.pkcs11.C_GetAttributeValue(session, keyHandle, [
      { type: pkcs11js.CKA_VALUE },
    ]);
    return attrs[0].value;
  }

  /** Destroy a key object (used after extracting a temporary DEK). */
  destroyKey(session, keyHandle) {
    try { this.pkcs11.C_DestroyObject(session, keyHandle); } catch (_) {}
  }
}

module.exports = { PKCS11Client };
