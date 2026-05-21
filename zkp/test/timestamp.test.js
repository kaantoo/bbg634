// timestamp.test.js — Tests for the timestamp_proof circuit
import { readFileSync, existsSync } from 'fs';
import { join, dirname } from 'path';
import { fileURLToPath } from 'url';
import * as snarkjs from 'snarkjs';

const __dirname = dirname(fileURLToPath(import.meta.url));
const BUILD_DIR = join(__dirname, '..', 'build');
const KEYS_DIR  = join(__dirname, '..', 'keys');

const WASM = join(BUILD_DIR, 'timestamp_proof_js', 'timestamp_proof.wasm');
const ZKEY = join(BUILD_DIR, 'timestamp_proof_final.zkey');
const VKEY_PATH = join(KEYS_DIR, 'timestamp_proof_vkey.json');

const artifactsPresent = existsSync(WASM) && existsSync(ZKEY) && existsSync(VKEY_PATH);

describe('TimestampProof circuit', () => {
  // Timestamps in seconds
  const JAN_2024 = '1704067200'; // 2024-01-01 00:00:00 UTC
  const DEC_2024 = '1735689599'; // 2024-12-31 23:59:59 UTC
  const MID_2024 = '1718928000'; // 2024-06-21 00:00:00 UTC
  const JAN_2023 = '1672531200'; // 2023-01-01
  const JAN_2025 = '1735689600'; // 2025-01-01

  const vectors = [
    { ts: MID_2024, start: JAN_2024, end: DEC_2024, desc: 'mid-2024 in 2024 range', expect: true },
    { ts: JAN_2024, start: JAN_2024, end: DEC_2024, desc: 'exact start boundary',  expect: true },
    { ts: DEC_2024, start: JAN_2024, end: DEC_2024, desc: 'exact end boundary',    expect: true },
    { ts: JAN_2023, start: JAN_2024, end: DEC_2024, desc: '2023 not in 2024 range', expect: false },
    { ts: JAN_2025, start: JAN_2024, end: DEC_2024, desc: '2025 not in 2024 range', expect: false },
  ];

  for (const v of vectors) {
    const skipIfNoArtifacts = artifactsPresent ? test : test.skip;
    skipIfNoArtifacts(`${v.desc} → ${v.expect ? 'VALID' : 'INVALID'}`, async () => {
      const input = { documentTimestamp: v.ts, startDate: v.start, endDate: v.end };
      if (v.expect) {
        const { proof, publicSignals } = await snarkjs.groth16.fullProve(input, WASM, ZKEY);
        const vKey = JSON.parse(readFileSync(VKEY_PATH, 'utf8'));
        const valid = await snarkjs.groth16.verify(vKey, publicSignals, proof);
        expect(valid).toBe(true);
      } else {
        await expect(snarkjs.groth16.fullProve(input, WASM, ZKEY)).rejects.toThrow();
      }
    }, 60000);
  }
});
