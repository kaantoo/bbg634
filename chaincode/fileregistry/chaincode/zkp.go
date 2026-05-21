package chaincode

import (
	"encoding/json"
	"fmt"
)

// ZKProofPayload is the expected structure of a ZKP proof JSON string.
// In Phase 4, this will be a Groth16 proof from snarkjs.
type ZKProofPayload struct {
	Protocol string     `json:"protocol"` // "groth16"
	Curve    string     `json:"curve"`    // "bn128"
	Pi_a     []string   `json:"pi_a"`
	Pi_b     [][]string `json:"pi_b"`
	Pi_c     []string   `json:"pi_c"`
}

// VerifyZKProof verifies a ZKP proof for clearance.
// Phase 3 stub: validates proof JSON structure and protocol, but does not
// perform actual cryptographic verification (Phase 4 implements Groth16 via Go binding).
//
// Returns nil if the proof passes structural validation.
func VerifyZKProof(zkProofJSON string, expectedLevel int) error {
	if zkProofJSON == "" {
		return fmt.Errorf("zkProof is required but empty")
	}

	// DEMO_BYPASS removed — even in PoC, structural validation is enforced.
	// Phase 4 adds real Groth16 pairing verification on top of this.

	var proof ZKProofPayload
	if err := json.Unmarshal([]byte(zkProofJSON), &proof); err != nil {
		return fmt.Errorf("zkProof is not valid JSON: %w", err)
	}
	if proof.Protocol != "groth16" {
		return fmt.Errorf("unsupported ZKP protocol %q: expected groth16", proof.Protocol)
	}
	if proof.Curve != "bn128" {
		return fmt.Errorf("unsupported ZKP curve %q: expected bn128", proof.Curve)
	}
	if len(proof.Pi_a) == 0 || len(proof.Pi_b) == 0 || len(proof.Pi_c) == 0 {
		return fmt.Errorf("zkProof is missing pi_a, pi_b, or pi_c fields")
	}
	if len([]byte(zkProofJSON)) > 8192 {
		return fmt.Errorf("zkProof exceeds maximum allowed size (8192 bytes)")
	}
	// NOTE: Real cryptographic pairing verification added in Phase 4 (Groth16/BN254).
	return nil
}
