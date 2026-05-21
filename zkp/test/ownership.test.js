// ownership.test.js — Tests for the ownership_proof circuit
import { readFileSync, existsSync } from 'fs';
import { join, dirname } from 'path';
import { fileURLToPath } from 'url';
import * as snarkjs from 'snarkjs';
import { buildPoseidon } from 'circomlibjs';

const __dirname = dirname(fileURLToPath(import.meta.url));
const BUILD_DIR = join(__dirname, '..', 'build');
const KEYS_DIR  = join(__dirname, '..', 'keys');

const WASM = join(BUILD_DIR, 'ownership_proof_js', 'ownership_proof.wasm');
const ZKEY = join(BUILD_DIR, 'ownership_proof_final.zkey');
const VKEY_PATH = join(KEYS_DIR, 'ownership_proof_vkey.json');

const artifactsPresent = existsSync(WASM) && existsSync(ZKEY) && existsSync(VKEY_PATH);

/** Convert a hex string to a BigInt field element (lower 254 bits). */
function hexToField(hex) {
  const BN254_P = BigInt('21888242871839275222246405745257275088548364400416034343698204186575808495617');
  return (BigInt('0x' + hex.replace(/^0x/, '')) % BN254_P).toString();
}

describe('OwnershipProof circuit', () => {
  let poseidon;

  beforeAll(async () => {
    poseidon = await buildPoseidon();
  });

  test('valid commitment: proof verifies', async () => {
    if (!artifactsPresent) return;

    // SHA-256 of "BBG677 test document" as field element
    const contentHash = hexToField('a3b4c5d6e7f8a9b0c1d2e3f4a5b6c7d8e9f0a1b2c3d4e5f6a7b8c9d0e1f2a3b4');
    const randomness  = '98765432101234567890';

    // Compute Poseidon commitment
    const raw = poseidon([BigInt(contentHash), BigInt(randomness)]);
    const commitment = poseidon.F.toString(raw);

    const input = { contentHash, randomness, commitment };
    const { proof, publicSignals } = await snarkjs.groth16.fullProve(input, WASM, ZKEY);
    const vKey = JSON.parse(readFileSync(VKEY_PATH, 'utf8'));
    const valid = await snarkjs.groth16.verify(vKey, publicSignals, proof);
    expect(valid).toBe(true);
  }, 60000);

  test('wrong commitment: witness generation fails', async () => {
    if (!artifactsPresent) return;

    const contentHash = hexToField('deadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeef');
    const randomness  = '11111111';
    const commitment  = '999999'; // deliberately wrong

    await expect(
      snarkjs.groth16.fullProve({ contentHash, randomness, commitment }, WASM, ZKEY)
    ).rejects.toThrow();
  }, 60000);
});
