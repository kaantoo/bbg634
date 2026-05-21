// Package verifier implements Groth16 BN254 proof verification using gnark-crypto.
// It reads verifying keys and proofs in snarkjs JSON format (as produced by snarkjs
// zkey export verificationkey and snarkjs groth16 prove).
//
// This package is embedded into the chaincode (Phase 4) replacing the Phase 3
// DEMO_BYPASS stub in chaincode/zkp.go.
//
// DEMO CEREMONY NOTE: The verifying keys shipped with this package were generated
// with a single-contributor trusted setup. Production deployment requires MPC ceremony.
package verifier

import (
	"encoding/json"
	"fmt"
	"math/big"

	"github.com/consensys/gnark-crypto/ecc/bn254"
	"github.com/consensys/gnark-crypto/ecc/bn254/fp"
	"github.com/consensys/gnark-crypto/ecc/bn254/fr"
)

// SnarkjsVKey is the JSON structure exported by: snarkjs zkey export verificationkey
type SnarkjsVKey struct {
	Protocol string     `json:"protocol"`
	Curve    string     `json:"curve"`
	NPublic  int        `json:"nPublic"`
	VkAlpha1 []string   `json:"vk_alpha_1"`
	VkBeta2  [][]string `json:"vk_beta_2"`
	VkGamma2 [][]string `json:"vk_gamma_2"`
	VkDelta2 [][]string `json:"vk_delta_2"`
	IC       [][]string `json:"IC"`
}

// SnarkjsProof is the JSON structure produced by: snarkjs groth16 prove
type SnarkjsProof struct {
	PiA      []string   `json:"pi_a"`
	PiB      [][]string `json:"pi_b"`
	PiC      []string   `json:"pi_c"`
	Protocol string     `json:"protocol"`
	Curve    string     `json:"curve"`
}

// VerifyGroth16 verifies a Groth16 BN254 proof against a snarkjs verifying key
// and public signals.
//
// vkJSON      — JSON bytes from snarkjs zkey export verificationkey
// proofJSON   — JSON bytes from snarkjs groth16 prove (pi_a/pi_b/pi_c)
// publicJSON  — JSON bytes from the public signals file (array of decimal strings)
//
// Returns nil if the proof is valid, error otherwise.
func VerifyGroth16(vkJSON, proofJSON, publicJSON []byte) error {
	// Parse inputs
	var vk SnarkjsVKey
	if err := json.Unmarshal(vkJSON, &vk); err != nil {
		return fmt.Errorf("parse vkey: %w", err)
	}
	if vk.Protocol != "groth16" || vk.Curve != "bn128" {
		return fmt.Errorf("unsupported protocol %q or curve %q", vk.Protocol, vk.Curve)
	}

	var proof SnarkjsProof
	if err := json.Unmarshal(proofJSON, &proof); err != nil {
		return fmt.Errorf("parse proof: %w", err)
	}

	var publicSignals []string
	if err := json.Unmarshal(publicJSON, &publicSignals); err != nil {
		return fmt.Errorf("parse public signals: %w", err)
	}
	if len(publicSignals) != vk.NPublic {
		return fmt.Errorf("expected %d public signals, got %d", vk.NPublic, len(publicSignals))
	}

	// Parse G1 points (vk_alpha_1, pi_a, pi_c, IC[i])
	alpha1, err := parseG1(vk.VkAlpha1)
	if err != nil {
		return fmt.Errorf("parse alpha1: %w", err)
	}
	piA, err := parseG1(proof.PiA)
	if err != nil {
		return fmt.Errorf("parse pi_a: %w", err)
	}
	piC, err := parseG1(proof.PiC)
	if err != nil {
		return fmt.Errorf("parse pi_c: %w", err)
	}

	// Parse G2 points (vk_beta_2, vk_gamma_2, vk_delta_2, pi_b)
	beta2, err := parseG2(vk.VkBeta2)
	if err != nil {
		return fmt.Errorf("parse beta2: %w", err)
	}
	gamma2, err := parseG2(vk.VkGamma2)
	if err != nil {
		return fmt.Errorf("parse gamma2: %w", err)
	}
	delta2, err := parseG2(vk.VkDelta2)
	if err != nil {
		return fmt.Errorf("parse delta2: %w", err)
	}
	piB, err := parseG2(proof.PiB)
	if err != nil {
		return fmt.Errorf("parse pi_b: %w", err)
	}

	// Compute vk_x = IC[0] + sum(public[i] * IC[i+1])
	vkX, err := computeVkX(vk.IC, publicSignals)
	if err != nil {
		return fmt.Errorf("compute vk_x: %w", err)
	}

	// Negate pi_a (Groth16 verification checks e(-A,B)*e(alpha,beta)*e(vkX,gamma)*e(C,delta)==1)
	piANeg := new(bn254.G1Affine).Neg(piA)

	// Multi-Miller loop: e(piA_neg, piB) * e(alpha1, beta2) * e(vkX, gamma2) * e(piC, delta2)
	ml, err := bn254.MillerLoop([]bn254.G1Affine{*piANeg, *alpha1, *vkX, *piC},
		[]bn254.G2Affine{*piB, *beta2, *gamma2, *delta2})
	if err != nil {
		return fmt.Errorf("miller loop: %w", err)
	}

	// Final exponentiation
	result := bn254.FinalExponentiation(&ml)

	// Check result == 1 in GT
	var one bn254.GT
	one.SetOne()
	if !result.Equal(&one) {
		return fmt.Errorf("proof verification failed: pairing check not satisfied")
	}
	return nil
}

// ── Helpers ──────────────────────────────────────────────────────────────────

// parseG1 parses a snarkjs G1 affine point from ["x", "y", "1"].
func parseG1(coords []string) (*bn254.G1Affine, error) {
	if len(coords) < 2 {
		return nil, fmt.Errorf("G1 point needs at least 2 coordinates, got %d", len(coords))
	}
	x, err := parseFp(coords[0])
	if err != nil {
		return nil, fmt.Errorf("G1.x: %w", err)
	}
	y, err := parseFp(coords[1])
	if err != nil {
		return nil, fmt.Errorf("G1.y: %w", err)
	}
	p := new(bn254.G1Affine)
	p.X = *x
	p.Y = *y
	return p, nil
}

// parseG2 parses a snarkjs G2 affine point from [["x0","x1"],["y0","y1"],["1","0"]].
func parseG2(coords [][]string) (*bn254.G2Affine, error) {
	if len(coords) < 2 {
		return nil, fmt.Errorf("G2 point needs at least 2 coordinate pairs, got %d", len(coords))
	}
	// snarkjs stores G2 in the format [imaginary, real] for each component
	x0, err := parseFp(coords[0][0])
	if err != nil {
		return nil, fmt.Errorf("G2.X.A0: %w", err)
	}
	x1, err := parseFp(coords[0][1])
	if err != nil {
		return nil, fmt.Errorf("G2.X.A1: %w", err)
	}
	y0, err := parseFp(coords[1][0])
	if err != nil {
		return nil, fmt.Errorf("G2.Y.A0: %w", err)
	}
	y1, err := parseFp(coords[1][1])
	if err != nil {
		return nil, fmt.Errorf("G2.Y.A1: %w", err)
	}

	p := new(bn254.G2Affine)
	p.X.A0 = *x0
	p.X.A1 = *x1
	p.Y.A0 = *y0
	p.Y.A1 = *y1
	return p, nil
}

// computeVkX computes IC[0] + sum(public[i] * IC[i+1]) in G1.
func computeVkX(ic [][]string, publicSignals []string) (*bn254.G1Affine, error) {
	if len(ic) < len(publicSignals)+1 {
		return nil, fmt.Errorf("IC length %d insufficient for %d public signals", len(ic), len(publicSignals))
	}
	vkX, err := parseG1(ic[0])
	if err != nil {
		return nil, fmt.Errorf("IC[0]: %w", err)
	}

	for i, sig := range publicSignals {
		scalar := new(big.Int)
		scalar.SetString(sig, 10)

		var frScalar fr.Element
		frScalar.SetBigInt(scalar)

		icI, err := parseG1(ic[i+1])
		if err != nil {
			return nil, fmt.Errorf("IC[%d]: %w", i+1, err)
		}

		// scalar * IC[i+1]
		var term bn254.G1Affine
		term.ScalarMultiplication(icI, frScalar.BigInt(new(big.Int)))

		vkX.Add(vkX, &term)
	}
	return vkX, nil
}

// parseFp parses a decimal string into a BN254 base field element.
func parseFp(s string) (*fp.Element, error) {
	n := new(big.Int)
	if _, ok := n.SetString(s, 10); !ok {
		return nil, fmt.Errorf("cannot parse %q as decimal integer", s)
	}
	var e fp.Element
	e.SetBigInt(n)
	return &e, nil
}
