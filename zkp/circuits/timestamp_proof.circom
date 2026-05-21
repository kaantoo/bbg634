pragma circom 2.1.0;

include "node_modules/circomlib/circuits/comparators.circom";

/*
 * TimestampProof — BBG677 Phase 4
 *
 * Proves that a document's creation timestamp falls within the
 * interval [startDate, endDate] — WITHOUT revealing the exact timestamp.
 *
 * All values are Unix timestamps (seconds since 1970-01-01T00:00:00Z).
 * 40-bit range supports dates up to year ~36812.
 *
 * Private inputs:
 *   documentTimestamp  — exact Unix timestamp of document creation
 *
 * Public inputs:
 *   startDate  — interval start (inclusive), Unix timestamp
 *   endDate    — interval end   (inclusive), Unix timestamp
 *
 * Constraints:
 *   1) documentTimestamp >= startDate
 *   2) documentTimestamp <= endDate
 *   3) startDate <= endDate  (valid interval sanity check)
 *
 * DEMO CEREMONY NOTE: Trusted setup is a single-contributor Powers of Tau.
 * Production requires MPC ceremony.
 */
template TimestampProof() {
    // ── Private inputs ─────────────────────────────────────────────
    signal input documentTimestamp;

    // ── Public inputs ──────────────────────────────────────────────
    signal input startDate;
    signal input endDate;

    // ── Constraint 1: documentTimestamp >= startDate ───────────────
    component gteStart = GreaterEqThan(40);
    gteStart.in[0] <== documentTimestamp;
    gteStart.in[1] <== startDate;
    gteStart.out === 1;

    // ── Constraint 2: documentTimestamp <= endDate ─────────────────
    component lteEnd = LessEqThan(40);
    lteEnd.in[0] <== documentTimestamp;
    lteEnd.in[1] <== endDate;
    lteEnd.out === 1;

    // ── Constraint 3: valid interval (startDate <= endDate) ────────
    component validRange = LessEqThan(40);
    validRange.in[0] <== startDate;
    validRange.in[1] <== endDate;
    validRange.out === 1;
}

component main { public [startDate, endDate] } = TimestampProof();
