pragma circom 2.1.0;

include "node_modules/circomlib/circuits/poseidon.circom";

/*
 * OwnershipProof — BBG677 Phase 4
 *
 * Proves knowledge of a file's content hash and randomness whose
 * Poseidon hash equals the public commitment — WITHOUT revealing
 * the actual content hash or randomness.
 *
 * Based on a Pedersen-style commitment: C = Poseidon(contentHash, randomness)
 *
 * Private inputs:
 *   contentHash  — SHA-256 of plaintext file, converted to field element
 *                  (lower 254 bits of the 256-bit SHA-256 value)
 *   randomness   — secret blinding factor r chosen by the file owner
 *
 * Public inputs:
 *   commitment   — Poseidon(contentHash, randomness), stored on-chain
 *
 * Constraint:
 *   Poseidon(contentHash, randomness) == commitment
 *
 * DEMO CEREMONY NOTE: Trusted setup is a single-contributor Powers of Tau.
 * Production requires MPC ceremony.
 */
template OwnershipProof() {
    // ── Private inputs ─────────────────────────────────────────────
    signal input contentHash;
    signal input randomness;

    // ── Public inputs ──────────────────────────────────────────────
    signal input commitment;

    // ── Compute Poseidon(contentHash, randomness) ──────────────────
    component poseidon = Poseidon(2);
    poseidon.inputs[0] <== contentHash;
    poseidon.inputs[1] <== randomness;

    // ── Constraint: computed commitment must match public value ─────
    poseidon.out === commitment;
}

component main { public [commitment] } = OwnershipProof();
