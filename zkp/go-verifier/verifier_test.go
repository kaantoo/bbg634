//go:build integration

package verifier_test

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/bbg677/zkp/verifier"
	"github.com/stretchr/testify/require"
)

// Integration test — requires build artifacts from npm run setup
// Run with: go test -tags=integration ./...
func TestVerifyGroth16_Clearance_Valid(t *testing.T) {
	keysDir := filepath.Join("..", "keys")
	proofDir := filepath.Join("..", "build", "proofs")

	vkJSON, err := os.ReadFile(filepath.Join(keysDir, "clearance_proof_vkey.json"))
	require.NoError(t, err, "run scripts/setup.sh first")

	proofJSON, err := os.ReadFile(filepath.Join(proofDir, "clearance_proof_proof.json"))
	require.NoError(t, err, "run scripts/prove.sh first")

	publicJSON, err := os.ReadFile(filepath.Join(proofDir, "clearance_proof_public.json"))
	require.NoError(t, err)

	err = verifier.VerifyGroth16(vkJSON, proofJSON, publicJSON)
	require.NoError(t, err, "proof should be valid")
}

func TestVerifyGroth16_InvalidProof(t *testing.T) {
	// Tampered proof: swap pi_a coordinates → pairing check fails
	vkJSON := []byte(`{"protocol":"groth16","curve":"bn128","nPublic":1,
        "vk_alpha_1":["1","2","1"],
        "vk_beta_2":[["1","0"],["2","0"],["1","0"]],
        "vk_gamma_2":[["1","0"],["2","0"],["1","0"]],
        "vk_delta_2":[["1","0"],["2","0"],["1","0"]],
        "IC":[["1","2","1"],["3","4","1"]]}`)
	proofJSON := []byte(`{"pi_a":["1","2","1"],"pi_b":[["1","0"],["2","0"],["1","0"]],"pi_c":["5","6","1"],"protocol":"groth16","curve":"bn128"}`)
	publicJSON := []byte(`["3"]`)

	// This uses random/invalid points — the pairing check will fail
	err := verifier.VerifyGroth16(vkJSON, proofJSON, publicJSON)
	// We expect either a parse error or a pairing failure
	require.Error(t, err)
}

func TestVerifyGroth16_WrongProtocol(t *testing.T) {
	vkJSON := []byte(`{"protocol":"plonk","curve":"bn128","nPublic":0,"vk_alpha_1":[],"vk_beta_2":[],"vk_gamma_2":[],"vk_delta_2":[],"IC":[]}`)
	err := verifier.VerifyGroth16(vkJSON, []byte(`{}`), []byte(`[]`))
	require.ErrorContains(t, err, "unsupported protocol")
}
