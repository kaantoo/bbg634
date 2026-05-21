/**
 * crypto.service.js — AES-256-GCM symmetric encryption/decryption
 *
 * Encrypt: plaintext + DEK → { ciphertext, iv, authTag }
 * Decrypt: { ciphertext, iv, authTag } + DEK → plaintext
 *
 * IV: 96-bit random (12 bytes) — GCM standard
 * Auth tag: 128-bit (16 bytes)
 */

import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'crypto';

const ALGO = 'aes-256-gcm';
const IV_LEN = 12;   // 96 bits — GCM recommended
const TAG_LEN = 16;  // 128 bits

/**
 * Encrypt plaintext with AES-256-GCM.
 * @param {Buffer} plaintext
 * @param {Buffer} dek  — 32-byte AES-256 key
 * @returns {{ ciphertext: Buffer, iv: Buffer, authTag: Buffer }}
 */
export function encryptAES256GCM(plaintext, dek) {
  if (dek.length !== 32) throw new Error(`DEK must be 32 bytes, got ${dek.length}`);
  const iv = randomBytes(IV_LEN);
  const cipher = createCipheriv(ALGO, dek, iv, { authTagLength: TAG_LEN });
  const ciphertext = Buffer.concat([cipher.update(plaintext), cipher.final()]);
  const authTag = cipher.getAuthTag();
  return { ciphertext, iv, authTag };
}

/**
 * Decrypt AES-256-GCM ciphertext.
 * @param {Buffer} ciphertext
 * @param {Buffer} iv — 12-byte IV
 * @param {Buffer} authTag — 16-byte auth tag
 * @param {Buffer} dek — 32-byte AES-256 key
 * @returns {Buffer} plaintext
 */
export function decryptAES256GCM(ciphertext, iv, authTag, dek) {
  if (dek.length !== 32) throw new Error(`DEK must be 32 bytes, got ${dek.length}`);
  const decipher = createDecipheriv(ALGO, dek, iv, { authTagLength: TAG_LEN });
  decipher.setAuthTag(authTag);
  return Buffer.concat([decipher.update(ciphertext), decipher.final()]);
}

/**
 * Compute SHA-256 of a buffer.
 * @param {Buffer} data
 * @returns {string} lowercase hex string (64 chars)
 */
export function sha256Hex(data) {
  return createHash('sha256').update(data).digest('hex');
}

/**
 * Pack { ciphertext, iv, authTag } into a single buffer for IPFS storage:
 *   [4B ciphertext-len][12B iv][16B authTag][ciphertext...]
 */
export function packEncrypted({ ciphertext, iv, authTag }) {
  const lenBuf = Buffer.alloc(4);
  lenBuf.writeUInt32BE(ciphertext.length, 0);
  return Buffer.concat([lenBuf, iv, authTag, ciphertext]);
}

/**
 * Unpack a buffer produced by packEncrypted.
 */
export function unpackEncrypted(packed) {
  if (!Buffer.isBuffer(packed) || packed.length < 32) {
    throw new Error(`Invalid packed buffer: too short (${packed?.length ?? 0} bytes)`);
  }
  const ctLen = packed.readUInt32BE(0);
  if (32 + ctLen > packed.length) {
    throw new Error(`Invalid packed buffer: declared ciphertext length ${ctLen} exceeds buffer`);
  }
  const iv         = packed.subarray(4, 16);
  const authTag    = packed.subarray(16, 32);
  const ciphertext = packed.subarray(32, 32 + ctLen);
  return { ciphertext, iv, authTag };
}
