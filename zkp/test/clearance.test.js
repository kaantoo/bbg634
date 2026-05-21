// clearance.test.js
// Tests for the clearance_proof Groth16 circuit.
// Requires: npm run compile && npm run setup to have been run first.
// If build artifacts are not present, tests are skipped gracefully.

import { readFileSync, existsSync } from 'fs';
import { join, dirname } from 'path';
import { fileURLToPath } from 'url';
import * as snarkjs from 'snarkjs';

const __dirname = dirname(fileURLToPath(import.meta.url));
const BUILD_DIR = join(__dirname, '..', 'build');
const KEYS_DIR  = join(__dirname, '..', 'keys');

const WASM = join(BUILD_DIR, 'clearance_proof_js', 'clearance_proof.wasm');
const ZKEY = join(BUILD_DIR, 'clearance_proof_final.zkey');
const VKEY_PATH = join(KEYS_DIR, 'clearance_proof_vkey.json');

const artifactsPresent = existsSync(WASM) && existsSync(ZKEY) && existsSync(VKEY_PATH);

// Helper: generate a proof and verify it
async function proveAndVerify(input) {
  const { proof, publicSignals } = await snarkjs.groth16.fullProve(input, WASM, ZKEY);
  const vKey = JSON.parse(readFileSync(VKEY_PATH, 'utf8'));
  const valid = await snarkjs.groth16.verify(vKey, publicSignals, proof);
  return { proof, publicSignals, valid };
}

describe('ClearanceProof circuit', () => {
  // Test vectors: (userClearance, requiredLevel, shouldSucceed)
  const testVectors = [
    { userClearance: '3', requiredLevel: '3', nonce: '11111', desc: 'GIZLI proves GIZLI', expect: true },
    { userClearance: '4', requiredLevel: '3', nonce: '22222', desc: 'COKGIZLI proves GIZLI', expect: true },
    { userClearance: '4', requiredLevel: '1', nonce: '33333', desc: 'COKGIZLI proves HO',   expect: true },
    { userClearance: '1', requiredLevel: '1', nonce: '44444', desc: 'HO proves HO',          expect: true },
    { userClearance: '2', requiredLevel: '3', nonce: '55555', desc: 'OZEL fails GIZLI',      expect: false },
    { userClearance: '1', requiredLevel: '4', nonce: '66666', desc: 'HO fails COKGIZLI',     expect: false },
  ];

  for (const tv of testVectors) {
    const skipIfNoArtifacts = artifactsPresent ? test : test.skip;

    skipIfNoArtifacts(`${tv.desc} → expect ${tv.expect ? 'VALID' : 'INVALID'}`, async () => {
      const input = {
        userClearance: tv.userClearance,
        userNonce: tv.nonce,
        requiredLevel: tv.requiredLevel,
      };

      if (tv.expect) {
        // Valid cases: proof should generate and verify
        const { valid } = await proveAndVerify(input);
        expect(valid).toBe(true);
      } else {
        // Invalid cases: circuit constraints should reject (witness generation fails)
        await expect(
          snarkjs.groth16.fullProve(input, WASM, ZKEY)
        ).rejects.toThrow();
      }
    }, 60000); // 60s timeout for proof generation
  }

  test('proof JSON has expected Groth16 structure', async () => {
    if (!artifactsPresent) return;
    const input = { userClearance: '3', userNonce: '99999', requiredLevel: '2' };
    const { proof } = await proveAndVerify(input);
    expect(proof.protocol).toBe('groth16');
    expect(proof.curve).toBe('bn128');
    expect(Array.isArray(proof.pi_a)).toBe(true);
    expect(Array.isArray(proof.pi_b)).toBe(true);
    expect(Array.isArray(proof.pi_c)).toBe(true);
  }, 60000);
});
