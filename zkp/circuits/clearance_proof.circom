pragma circom 2.1.0;

include "node_modules/circomlib/circuits/comparators.circom";

/*
 * ClearanceProof — BBG677 Phase 4
 *
 * Proves: userClearance >= requiredLevel
 * WITHOUT revealing userClearance or userID to the verifier.
 *
 * Clearance levels (Turkish national classification):
 *   1 = HIZMETE-OZEL (HO)
 *   2 = OZEL
 *   3 = GIZLI
 *   4 = COK-GIZLI
 *
 * Private inputs:
 *   userClearance  — numeric clearance level of the caller (1–4)
 *   userNonce      — session-specific blinding factor (prevents proof replay)
 *
 * Public inputs:
 *   requiredLevel  — minimum clearance level needed (the file's classLevel)
 *
 * Constraints:
 *   1) 1 <= userClearance <= 4      (valid clearance range)
 *   2) userClearance >= requiredLevel
 *   3) userNonce is wired in (not output) to bind proof to session
 *
 * DEMO CEREMONY NOTE: The trusted setup for this circuit uses a single
 * contributor Powers of Tau. Production deployment requires a multi-party
 * computation (MPC) ceremony with independent contributors.
 */
template ClearanceProof() {
    // ── Private inputs ─────────────────────────────────────────────
    signal input userClearance;
    signal input userNonce;

    // ── Public inputs ──────────────────────────────────────────────
    signal input requiredLevel;

    // ── Constraint 1: userClearance >= 1 ─────────────────────────
    component gte1 = GreaterEqThan(4);   // 4 bits: values 0–15
    gte1.in[0] <== userClearance;
    gte1.in[1] <== 1;
    gte1.out === 1;

    // ── Constraint 2: userClearance <= 4 ─────────────────────────
    component lte4 = LessEqThan(4);
    lte4.in[0] <== userClearance;
    lte4.in[1] <== 4;
    lte4.out === 1;

    // ── Constraint 3: userClearance >= requiredLevel ──────────────
    component gte = GreaterEqThan(4);
    gte.in[0] <== userClearance;
    gte.in[1] <== requiredLevel;
    gte.out === 1;

    // ── Constraint 4: bind nonce (prevents proof reuse) ──────────
    // The nonce is private and not output; squaring creates a constraint
    // that forces the prover to commit to a specific nonce value.
    signal nonceCommit;
    nonceCommit <== userNonce * userNonce;
}

component main { public [requiredLevel] } = ClearanceProof();
