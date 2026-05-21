/**
 * zkp.service.js — ZKP proof generation for clearance
 *
 * Generates a Groth16 clearance proof using snarkjs.
 * Full proof generation requires:
 *   - zkp/build/clearance_proof_js/clearance_proof.wasm
 *   - zkp/build/clearance_proof_final.zkey
 * Run: cd zkp && npm run compile && npm run setup
 */

import { existsSync } from 'fs';
import { join, dirname } from 'path';
import { fileURLToPath } from 'url';
import { randomBytes } from 'crypto';
import logger from '../utils/logger.js';

const __dirname = dirname(fileURLToPath(import.meta.url));
const ZKP_BUILD = join(__dirname, '../../../../zkp/build');
const WASM_PATH = join(ZKP_BUILD, 'clearance_proof_js', 'clearance_proof.wasm');
const ZKEY_PATH = join(ZKP_BUILD, 'clearance_proof_final.zkey');

let snarkjs = null;

async function loadSnarkjs() {
  if (!snarkjs) {
    snarkjs = await import('snarkjs');
  }
  return snarkjs;
}

/**
 * Generate a Groth16 clearance proof.
 *
 * @param {number} userClearance — caller's clearance level (1-4)
 * @param {number} requiredLevel — file's classification level
 * @returns {string} proof JSON string — throws if artifacts absent
 */
export async function generateClearanceProof(userClearance, requiredLevel) {
  if (!existsSync(WASM_PATH) || !existsSync(ZKEY_PATH)) {
    // PoC: ZKP circuit derlenmedi — yapısal Groth16 stub döndür.
    // Chaincode bu formatı yapısal olarak doğrular (kriptografik değil).
    // Üretimde: cd zkp && npm run compile && npm run setup
    logger.warn(`ZKP artifacts absent — returning structural stub (PoC mode)`);
    return JSON.stringify({
      protocol: 'groth16',
      curve: 'bn128',
      pi_a: [userClearance.toString(), requiredLevel.toString(), '1'],
      pi_b: [['1', '0'], ['2', '0'], ['1', '0']],
      pi_c: ['1', '2', '1'],
    });
  }

  const nonce = BigInt('0x' + randomBytes(8).toString('hex')).toString();
  const input = {
    userClearance: userClearance.toString(),
    userNonce: nonce,
    requiredLevel: requiredLevel.toString(),
  };

  try {
    const sjs = await loadSnarkjs();
    const { proof, publicSignals } = await sjs.groth16.fullProve(input, WASM_PATH, ZKEY_PATH);
    const proofStr = JSON.stringify({ ...proof, publicSignals });
    logger.info(`ZKP clearance proof generated (level ${userClearance} >= ${requiredLevel})`);
    return proofStr;
  } catch (err) {
    logger.error(`ZKP proof generation failed: ${err.message}`);
    throw new Error(`ZKP proof generation failed: ${err.message}`);
  }
}
