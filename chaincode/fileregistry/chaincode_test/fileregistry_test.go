package chaincode_test

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/asn1"
	"encoding/json"
	"encoding/pem"
	"fmt"
	"math/big"
	"strings"
	"testing"
	"time"

	"github.com/bbg677/chaincode/fileregistry/chaincode"
	"github.com/hyperledger/fabric-chaincode-go/pkg/cid"
	"github.com/hyperledger/fabric-chaincode-go/shim"
	"github.com/hyperledger/fabric-chaincode-go/shimtest"
	"github.com/hyperledger/fabric-contract-api-go/contractapi"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

// ─── Compile-time interface assertions ───────────────────────────────────────

var _ contractapi.TransactionContextInterface = (*MockTransactionContext)(nil)
var _ cid.ClientIdentity = (*MockClientIdentity)(nil)

// ─── Fabric CA attribute extension builder ───────────────────────────────────

// hfAttrOID is the OID used by Fabric CA for custom attributes embedded in X.509 certs.
var hfAttrOID = asn1.ObjectIdentifier{1, 2, 3, 4, 5, 6, 7, 8, 1}

type fabricAttrsEnvelope struct {
	Attrs map[string]string `json:"attrs"`
}

// buildFabricAttrExtension encodes attributes in the Fabric CA X.509 extension format.
func buildFabricAttrExtension(attrs map[string]string) (pkix.Extension, error) {
	env := fabricAttrsEnvelope{Attrs: attrs}
	jsonBytes, err := json.Marshal(env)
	if err != nil {
		return pkix.Extension{}, err
	}
	// Fabric CA wraps the JSON as an ASN.1 OCTET STRING
	rawVal, err := asn1.Marshal(jsonBytes)
	if err != nil {
		return pkix.Extension{}, err
	}
	return pkix.Extension{
		Id:       hfAttrOID,
		Critical: false,
		Value:    rawVal,
	}, nil
}

// buildTestCert generates a self-signed X.509 cert embedding the given clearance attribute.
func buildTestCert(t *testing.T, mspID, cn, clearance string) *x509.Certificate {
	t.Helper()
	priv, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	require.NoError(t, err)

	attrExt, err := buildFabricAttrExtension(map[string]string{"clearance": clearance})
	require.NoError(t, err)

	template := x509.Certificate{
		SerialNumber: big.NewInt(time.Now().UnixNano()),
		Subject: pkix.Name{
			CommonName:   cn,
			Organization: []string{mspID},
		},
		NotBefore:             time.Now().Add(-time.Hour),
		NotAfter:              time.Now().Add(24 * time.Hour),
		KeyUsage:              x509.KeyUsageDigitalSignature,
		ExtraExtensions:       []pkix.Extension{attrExt},
		BasicConstraintsValid: true,
	}

	certDER, err := x509.CreateCertificate(rand.Reader, &template, &template, &priv.PublicKey, priv)
	require.NoError(t, err)

	cert, err := x509.ParseCertificate(certDER)
	require.NoError(t, err)
	return cert
}

// pemEncode PEM-encodes a DER certificate.
func pemEncode(cert *x509.Certificate) []byte {
	return pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: cert.Raw})
}

// ─── MockClientIdentity ──────────────────────────────────────────────────────

// MockClientIdentity implements cid.ClientIdentity.
// It exposes the clearance attribute directly without parsing ASN.1 in tests,
// keeping tests fast and deterministic.
type MockClientIdentity struct {
	mspID     string
	cert      *x509.Certificate
	clearance string // value returned for the "clearance" attribute
}

func (m *MockClientIdentity) GetID() (string, error) {
	return fmt.Sprintf("x509::%s::%s", m.cert.Subject.String(), m.mspID), nil
}

func (m *MockClientIdentity) GetMSPID() (string, error) {
	return m.mspID, nil
}

func (m *MockClientIdentity) GetAttributeValue(attrName string) (string, bool, error) {
	if attrName == "clearance" {
		if m.clearance == "" {
			return "", false, nil
		}
		return m.clearance, true, nil
	}
	return "", false, nil
}

func (m *MockClientIdentity) AssertAttributeValue(attrName, attrValue string) error {
	val, found, err := m.GetAttributeValue(attrName)
	if err != nil {
		return err
	}
	if !found || val != attrValue {
		return fmt.Errorf("attribute %q: expected %q, got %q (found=%v)", attrName, attrValue, val, found)
	}
	return nil
}

func (m *MockClientIdentity) GetX509Certificate() (*x509.Certificate, error) {
	return m.cert, nil
}

// ─── MockTransactionContext ───────────────────────────────────────────────────

// MockTransactionContext implements contractapi.TransactionContextInterface.
// It combines a shimtest.MockStub for ledger operations with a MockClientIdentity
// for X.509 attribute-based access control testing.
type MockTransactionContext struct {
	stub     *shimtest.MockStub
	identity *MockClientIdentity
}

// GetStub returns the underlying shim.ChaincodeStubInterface.
// shimtest.MockStub implements shim.ChaincodeStubInterface.
func (m *MockTransactionContext) GetStub() shim.ChaincodeStubInterface {
	return m.stub
}

// GetClientIdentity returns the mock client identity implementing cid.ClientIdentity.
func (m *MockTransactionContext) GetClientIdentity() cid.ClientIdentity {
	return m.identity
}

// ─── Test context factory ─────────────────────────────────────────────────────

// newTestContext constructs a MockTransactionContext configured with the given clearance.
// clearance must be one of: "HO", "OZEL", "GIZLI", "COKGIZLI".
func newTestContext(t *testing.T, clearance string) (*MockTransactionContext, *shimtest.MockStub) {
	t.Helper()

	stub := shimtest.NewMockStub("fileregistry", nil)
	txID := fmt.Sprintf("txid-%s-%d", clearance, time.Now().UnixNano())
	stub.MockTransactionStart(txID)

	cert := buildTestCert(t, "Org1MSP", "testuser-"+clearance, clearance)

	identity := &MockClientIdentity{
		mspID:     "Org1MSP",
		cert:      cert,
		clearance: clearance,
	}

	ctx := &MockTransactionContext{
		stub:     stub,
		identity: identity,
	}
	return ctx, stub
}

// ─── Test constants ───────────────────────────────────────────────────────────

const (
	// validSHA256 is a 64-char lowercase hex string (sha256("abc"))
	validSHA256    = "ba7816bf8f01cfea414140de5dae2ec73b00361bbef0469348423f656b6a3ddc"
	validCIDv0     = "QmZ4tDuvesekSs4qM5ZBKpXiZGun7S2CYtEZRB3DYXkjGx"
	validZKProof   = "DEMO_BYPASS"
	validTimestamp = "2026-01-01T00:00:00Z"
	futureExpiry   = "2027-01-01T00:00:00Z"
	pastExpiry     = "2020-01-01T00:00:00Z"
)

// ─── Helpers ──────────────────────────────────────────────────────────────────

func newCC() *chaincode.FileRegistryChaincode {
	return &chaincode.FileRegistryChaincode{}
}

// registerTestFile registers a file and returns its ledger fileID.
// Scans stub.State for the FILE~ key written by RegisterFile.
func registerTestFile(
	t *testing.T,
	cc *chaincode.FileRegistryChaincode,
	ctx *MockTransactionContext,
	fileCID, sha256, label, ownerID, ts, zkProof string,
) string {
	t.Helper()
	err := cc.RegisterFile(ctx, fileCID, sha256, label, ownerID, ts, zkProof)
	require.NoError(t, err, "registerTestFile: RegisterFile must succeed")

	stub := ctx.stub
	for key, val := range stub.State {
		if strings.HasPrefix(key, "FILE~") {
			var rec chaincode.FileRecord
			if e := json.Unmarshal(val, &rec); e == nil && rec.OwnerID == ownerID {
				return rec.FileID
			}
		}
	}
	t.Fatal("registerTestFile: FILE~ key not found after RegisterFile")
	return ""
}

// ─── RegisterFile tests ───────────────────────────────────────────────────────

func TestRegisterFile_Success(t *testing.T) {
	cc := newCC()
	ctx, stub := newTestContext(t, "GIZLI")

	err := cc.RegisterFile(ctx, validCIDv0, validSHA256, chaincode.LabelGIZLI,
		"owner1", validTimestamp, validZKProof)
	require.NoError(t, err)

	found := false
	for key, val := range stub.State {
		if strings.HasPrefix(key, "FILE~") {
			found = true
			var rec chaincode.FileRecord
			require.NoError(t, json.Unmarshal(val, &rec))
			assert.Equal(t, chaincode.LabelGIZLI, rec.ClassLabel)
			assert.Equal(t, 3, rec.ClassLevel)
			assert.Equal(t, "owner1", rec.OwnerID)
			assert.Equal(t, chaincode.DocTypeFile, rec.DocType)
			assert.NotEmpty(t, rec.FileID)
			assert.NotEmpty(t, rec.RegisteredAt)
		}
	}
	assert.True(t, found, "expected FILE~ key in ledger state after RegisterFile")
}

func TestRegisterFile_AllClassificationLevels(t *testing.T) {
	tests := []struct {
		clearance string
		label     string
		level     int
		cid       string
	}{
		{"HO", chaincode.LabelHO, 1, "Qm" + strings.Repeat("a", 44)},
		{"OZEL", chaincode.LabelOZEL, 2, "Qm" + strings.Repeat("b", 44)},
		{"GIZLI", chaincode.LabelGIZLI, 3, "Qm" + strings.Repeat("c", 44)},
		{"COKGIZLI", chaincode.LabelCOKGIZLI, 4, "Qm" + strings.Repeat("d", 44)},
	}
	for _, tc := range tests {
		tc := tc
		t.Run(tc.label, func(t *testing.T) {
			cc := newCC()
			ctx, _ := newTestContext(t, tc.clearance)
			err := cc.RegisterFile(ctx, tc.cid, validSHA256, tc.label,
				"owner1", validTimestamp, validZKProof)
			assert.NoError(t, err)
		})
	}
}

func TestRegisterFile_InsufficientClearance(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "OZEL") // level 2, insufficient for GIZLI (level 3)

	err := cc.RegisterFile(ctx, validCIDv0, validSHA256, chaincode.LabelGIZLI,
		"owner1", validTimestamp, validZKProof)
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "insufficient clearance")
}

func TestRegisterFile_InvalidClassLabel(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "COKGIZLI")

	err := cc.RegisterFile(ctx, validCIDv0, validSHA256, "TOP-SECRET",
		"owner1", validTimestamp, validZKProof)
	require.Error(t, err)
	assert.Contains(t, err.Error(), "invalid classLabel")
}

func TestRegisterFile_InvalidSHA256(t *testing.T) {
	tests := []struct{ name, hash string }{
		{"too short", "abc123"},
		{"uppercase hex", strings.ToUpper(validSHA256)},
		{"non-hex chars", strings.Repeat("g", 64)},
	}
	for _, tc := range tests {
		tc := tc
		t.Run(tc.name, func(t *testing.T) {
			cc := newCC()
			ctx, _ := newTestContext(t, "GIZLI")
			err := cc.RegisterFile(ctx, validCIDv0, tc.hash, chaincode.LabelGIZLI,
				"owner1", validTimestamp, validZKProof)
			require.Error(t, err)
			assert.Contains(t, strings.ToLower(err.Error()), "sha256")
		})
	}
}

func TestRegisterFile_InvalidCID(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	err := cc.RegisterFile(ctx, "short", validSHA256, chaincode.LabelGIZLI,
		"owner1", validTimestamp, validZKProof)
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "cid")
}

func TestRegisterFile_InvalidTimestamp(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	err := cc.RegisterFile(ctx, validCIDv0, validSHA256, chaincode.LabelGIZLI,
		"owner1", "not-a-timestamp", validZKProof)
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "rfc3339")
}

func TestRegisterFile_MissingRequiredFields(t *testing.T) {
	tests := []struct {
		name       string
		cid        string
		sha256     string
		classLabel string
		ownerID    string
		ts         string
		zkProof    string
	}{
		{"missing cid", "", validSHA256, chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof},
		{"missing sha256", validCIDv0, "", chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof},
		{"missing classLabel", validCIDv0, validSHA256, "", "owner1", validTimestamp, validZKProof},
		{"missing ownerID", validCIDv0, validSHA256, chaincode.LabelGIZLI, "", validTimestamp, validZKProof},
		{"missing timestamp", validCIDv0, validSHA256, chaincode.LabelGIZLI, "owner1", "", validZKProof},
		{"missing zkProof", validCIDv0, validSHA256, chaincode.LabelGIZLI, "owner1", validTimestamp, ""},
	}
	for _, tc := range tests {
		tc := tc
		t.Run(tc.name, func(t *testing.T) {
			cc := newCC()
			ctx, _ := newTestContext(t, "COKGIZLI")
			err := cc.RegisterFile(ctx, tc.cid, tc.sha256, tc.classLabel,
				tc.ownerID, tc.ts, tc.zkProof)
			assert.Error(t, err)
		})
	}
}

func TestRegisterFile_DuplicateCID(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	// First registration succeeds
	err := cc.RegisterFile(ctx, validCIDv0, validSHA256, chaincode.LabelHO,
		"owner1", validTimestamp, validZKProof)
	require.NoError(t, err)

	// Second registration with same CID must fail
	err = cc.RegisterFile(ctx, validCIDv0, validSHA256, chaincode.LabelHO,
		"owner2", validTimestamp, validZKProof)
	require.Error(t, err)
	assert.Contains(t, err.Error(), "already registered")
}

// ─── GrantAccess tests ────────────────────────────────────────────────────────

func TestGrantAccess_Success(t *testing.T) {
	cc := newCC()
	ctx, stub := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)

	err := cc.GrantAccess(ctx, fileID, "Org2MSP::bob", futureExpiry, "Needed for Project Alpha audit")
	require.NoError(t, err)

	// Verify GRANT~ key in state
	found := false
	for key, val := range stub.State {
		if strings.HasPrefix(key, "GRANT~") {
			found = true
			var g chaincode.AccessGrant
			require.NoError(t, json.Unmarshal(val, &g))
			assert.Equal(t, fileID, g.FileID)
			assert.Equal(t, "Org2MSP::bob", g.GranteeID)
			assert.False(t, g.Revoked)
			assert.NotEmpty(t, g.Justification)
			assert.Equal(t, chaincode.DocTypeGrant, g.DocType)
		}
	}
	assert.True(t, found, "expected GRANT~ key in state")
}

func TestGrantAccess_MissingJustification(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)

	err := cc.GrantAccess(ctx, fileID, "Org2MSP::bob", futureExpiry, "")
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "justification")
}

func TestGrantAccess_ExpiredDate(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)

	err := cc.GrantAccess(ctx, fileID, "Org2MSP::bob", pastExpiry, "justification")
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "future")
}

func TestGrantAccess_FileNotFound(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	err := cc.GrantAccess(ctx, "nonexistent-file", "Org2MSP::bob", futureExpiry, "justification")
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "not found")
}

func TestGrantAccess_InsufficientClearanceToGrant(t *testing.T) {
	cc := newCC()
	ctxGIZLI, _ := newTestContext(t, "GIZLI")
	fileID := registerTestFile(t, cc, ctxGIZLI, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)

	// Build a low-clearance context that shares the same stub/ledger state
	ctxOZEL, _ := newTestContext(t, "OZEL")
	ctxOZEL.stub = ctxGIZLI.stub

	err := cc.GrantAccess(ctxOZEL, fileID, "Org2MSP::bob", futureExpiry, "justification")
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "insufficient clearance")
}

func TestGrantAccess_DuplicateGrantRejected(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)

	require.NoError(t, cc.GrantAccess(ctx, fileID, "Org2MSP::bob", futureExpiry, "first grant"))
	err := cc.GrantAccess(ctx, fileID, "Org2MSP::bob", futureExpiry, "second attempt")
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "active grant")
}

// ─── VerifyIntegrity tests ────────────────────────────────────────────────────

// Note: VerifyIntegrity for PDC-backed files (levels 2-4) requires real peer PDC access.
// Tests here use level 1 (HO) which stores private data in public state, making it
// accessible from MockStub without PDC support.

func TestVerifyIntegrity_Match(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelHO, "owner1", validTimestamp, validZKProof)

	match, err := cc.VerifyIntegrity(ctx, fileID, validSHA256)
	require.NoError(t, err)
	assert.True(t, match)
}

func TestVerifyIntegrity_Match_CaseInsensitive(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelHO, "owner1", validTimestamp, validZKProof)

	upperHash := strings.ToUpper(validSHA256)
	match, err := cc.VerifyIntegrity(ctx, fileID, upperHash)
	require.NoError(t, err)
	assert.True(t, match, "VerifyIntegrity must use strings.EqualFold for case-insensitive comparison")
}

func TestVerifyIntegrity_Mismatch(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelHO, "owner1", validTimestamp, validZKProof)

	wrongHash := strings.Repeat("b", 64)
	match, err := cc.VerifyIntegrity(ctx, fileID, wrongHash)
	require.NoError(t, err)
	assert.False(t, match)
}

func TestVerifyIntegrity_FileNotFound(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	_, err := cc.VerifyIntegrity(ctx, "nonexistent-file", validSHA256)
	require.Error(t, err)
}

// ─── LogAccess tests ──────────────────────────────────────────────────────────

func TestLogAccess_Success(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelHO, "owner1", validTimestamp, validZKProof)

	err := cc.LogAccess(ctx, fileID, "Org2MSP::alice", chaincode.ActionRead)
	assert.NoError(t, err)
}

func TestLogAccess_AllValidActions(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")
	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelHO, "owner1", validTimestamp, validZKProof)

	for _, action := range []string{
		chaincode.ActionRead,
		chaincode.ActionDownload,
		chaincode.ActionDenied,
		chaincode.ActionVerify,
		chaincode.ActionGrant,
		chaincode.ActionRevoke,
		chaincode.ActionRegister,
	} {
		action := action
		t.Run(action, func(t *testing.T) {
			err := cc.LogAccess(ctx, fileID, "Org2MSP::alice", action)
			assert.NoError(t, err)
		})
	}
}

func TestLogAccess_InvalidAction(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")
	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelHO, "owner1", validTimestamp, validZKProof)

	err := cc.LogAccess(ctx, fileID, "Org2MSP::alice", "INVALID_ACTION")
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "unknown action")
}

func TestLogAccess_EmptyFields(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")
	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelHO, "owner1", validTimestamp, validZKProof)

	tests := []struct {
		name       string
		fileID     string
		accessorID string
		action     string
	}{
		{"empty fileID", "", "Org2MSP::alice", chaincode.ActionRead},
		{"empty accessorID", fileID, "", chaincode.ActionRead},
		{"empty action", fileID, "Org2MSP::alice", ""},
	}
	for _, tc := range tests {
		tc := tc
		t.Run(tc.name, func(t *testing.T) {
			err := cc.LogAccess(ctx, tc.fileID, tc.accessorID, tc.action)
			assert.Error(t, err)
		})
	}
}

// ─── RevokeAccess tests ───────────────────────────────────────────────────────

func TestRevokeAccess_Success(t *testing.T) {
	cc := newCC()
	ctx, stub := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)
	require.NoError(t, cc.GrantAccess(ctx, fileID, "Org2MSP::bob", futureExpiry, "need-to-know"))

	err := cc.RevokeAccess(ctx, fileID, "Org2MSP::bob", "access no longer required")
	require.NoError(t, err)

	// Verify the grant is now marked revoked
	found := false
	for key, val := range stub.State {
		if strings.HasPrefix(key, "GRANT~") {
			var g chaincode.AccessGrant
			if e := json.Unmarshal(val, &g); e == nil {
				if g.FileID == fileID && g.GranteeID == "Org2MSP::bob" {
					found = true
					assert.True(t, g.Revoked)
					assert.Equal(t, "access no longer required", g.RevokeReason)
					assert.NotEmpty(t, g.RevokedAt)
				}
			}
		}
	}
	assert.True(t, found, "expected revoked grant record in state")
}

func TestRevokeAccess_MissingReason(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)
	require.NoError(t, cc.GrantAccess(ctx, fileID, "Org2MSP::bob", futureExpiry, "need-to-know"))

	err := cc.RevokeAccess(ctx, fileID, "Org2MSP::bob", "") // empty reason
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "reason")
}

func TestRevokeAccess_NoActiveGrant(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)

	err := cc.RevokeAccess(ctx, fileID, "Org2MSP::nonexistent", "some reason")
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "no active grant")
}

func TestRevokeAccess_AlreadyRevoked(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)
	require.NoError(t, cc.GrantAccess(ctx, fileID, "Org2MSP::bob", futureExpiry, "need-to-know"))
	require.NoError(t, cc.RevokeAccess(ctx, fileID, "Org2MSP::bob", "first revocation"))

	// Second revocation: no active grant should exist
	err := cc.RevokeAccess(ctx, fileID, "Org2MSP::bob", "second revocation attempt")
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "no active grant")
}

// ─── QueryFilesByOwner tests ──────────────────────────────────────────────────

func TestQueryFilesByOwner(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	cid1 := "Qm" + strings.Repeat("a", 44)
	cid2 := "Qm" + strings.Repeat("b", 44)
	cid3 := "Qm" + strings.Repeat("c", 44)

	registerTestFile(t, cc, ctx, cid1, validSHA256, chaincode.LabelHO, "owner1", validTimestamp, validZKProof)
	registerTestFile(t, cc, ctx, cid2, validSHA256, chaincode.LabelHO, "owner1", validTimestamp, validZKProof)
	registerTestFile(t, cc, ctx, cid3, validSHA256, chaincode.LabelHO, "owner2", validTimestamp, validZKProof)

	results, err := cc.QueryFilesByOwner(ctx, "owner1")
	require.NoError(t, err)
	assert.Len(t, results, 2, "expected 2 files for owner1")
	for _, r := range results {
		assert.Equal(t, "owner1", r.Record.OwnerID)
	}

	results2, err := cc.QueryFilesByOwner(ctx, "owner2")
	require.NoError(t, err)
	assert.Len(t, results2, 1, "expected 1 file for owner2")
	assert.Equal(t, "owner2", results2[0].Record.OwnerID)
}

func TestQueryFilesByOwner_EmptyResult(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	results, err := cc.QueryFilesByOwner(ctx, "no-such-owner")
	require.NoError(t, err)
	assert.Empty(t, results)
}

func TestQueryFilesByOwner_EmptyOwnerID(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	_, err := cc.QueryFilesByOwner(ctx, "")
	require.Error(t, err)
}

// ─── QueryAuditTrail tests ────────────────────────────────────────────────────

func TestQueryAuditTrail(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	// RegisterFile creates 1 REGISTER audit entry
	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)

	// GrantAccess creates 1 GRANT audit entry
	require.NoError(t, cc.GrantAccess(ctx, fileID, "Org2MSP::bob", futureExpiry, "unit test"))

	results, err := cc.QueryAuditTrail(ctx, fileID)
	require.NoError(t, err)
	assert.GreaterOrEqual(t, len(results), 2, "expected at least REGISTER and GRANT audit entries")

	actions := make(map[string]bool)
	for _, r := range results {
		actions[r.Record.Action] = true
		assert.Equal(t, fileID, r.Record.FileID)
		assert.NotEmpty(t, r.Record.EntryID)
		assert.NotEmpty(t, r.Record.Timestamp)
		assert.Equal(t, chaincode.DocTypeAudit, r.Record.DocType)
	}
	assert.True(t, actions[chaincode.ActionRegister], "expected REGISTER in audit trail")
	assert.True(t, actions[chaincode.ActionGrant], "expected GRANT in audit trail")
}

func TestQueryAuditTrail_Empty(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	results, err := cc.QueryAuditTrail(ctx, "nonexistent-file-id")
	require.NoError(t, err)
	assert.Empty(t, results)
}

func TestQueryAuditTrail_MultipleActions(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)

	require.NoError(t, cc.LogAccess(ctx, fileID, "Org2MSP::alice", chaincode.ActionRead))
	require.NoError(t, cc.LogAccess(ctx, fileID, "Org2MSP::alice", chaincode.ActionDownload))
	require.NoError(t, cc.GrantAccess(ctx, fileID, "Org2MSP::charlie", futureExpiry, "project bravo"))
	require.NoError(t, cc.RevokeAccess(ctx, fileID, "Org2MSP::charlie", "project completed"))

	results, err := cc.QueryAuditTrail(ctx, fileID)
	require.NoError(t, err)
	// Expect: REGISTER + READ + DOWNLOAD + GRANT + REVOKE = 5
	assert.GreaterOrEqual(t, len(results), 5)
}

// ─── GetFile tests ────────────────────────────────────────────────────────────

func TestGetFile_Success(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	fileID := registerTestFile(t, cc, ctx, validCIDv0, validSHA256,
		chaincode.LabelGIZLI, "owner1", validTimestamp, validZKProof)

	rec, err := cc.GetFile(ctx, fileID)
	require.NoError(t, err)
	assert.Equal(t, fileID, rec.FileID)
	assert.Equal(t, chaincode.LabelGIZLI, rec.ClassLabel)
	assert.Equal(t, 3, rec.ClassLevel)
	assert.Equal(t, "owner1", rec.OwnerID)
	assert.Equal(t, "Org1MSP", rec.RegisteredBy)
}

func TestGetFile_NotFound(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "HO")

	_, err := cc.GetFile(ctx, "nonexistent-file-id")
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "not found")
}

// ─── ZKP tests ────────────────────────────────────────────────────────────────

func TestZKProof_DemoBypass(t *testing.T) {
	assert.NoError(t, chaincode.VerifyZKProof("DEMO_BYPASS", 3))
}

func TestZKProof_EmptyString(t *testing.T) {
	err := chaincode.VerifyZKProof("", 3)
	require.Error(t, err)
	assert.Contains(t, strings.ToLower(err.Error()), "empty")
}

func TestZKProof_InvalidJSON(t *testing.T) {
	err := chaincode.VerifyZKProof("not-valid-json", 3)
	require.Error(t, err)
	assert.Contains(t, err.Error(), "not valid JSON")
}

func TestZKProof_WrongProtocol(t *testing.T) {
	proof := `{"protocol":"plonk","curve":"bn128","pi_a":["1"],"pi_b":[["1"]],"pi_c":["1"]}`
	err := chaincode.VerifyZKProof(proof, 3)
	require.Error(t, err)
	assert.Contains(t, err.Error(), "groth16")
}

func TestZKProof_WrongCurve(t *testing.T) {
	proof := `{"protocol":"groth16","curve":"bls12","pi_a":["1"],"pi_b":[["1"]],"pi_c":["1"]}`
	err := chaincode.VerifyZKProof(proof, 3)
	require.Error(t, err)
	assert.Contains(t, err.Error(), "bn128")
}

func TestZKProof_MissingPiFields(t *testing.T) {
	proof := `{"protocol":"groth16","curve":"bn128","pi_a":[],"pi_b":[],"pi_c":[]}`
	err := chaincode.VerifyZKProof(proof, 3)
	require.Error(t, err)
	assert.Contains(t, err.Error(), "pi_a")
}

func TestZKProof_ValidStructure(t *testing.T) {
	proof := `{"protocol":"groth16","curve":"bn128","pi_a":["1","2","3"],"pi_b":[["1","2"],["3","4"],["0","1"]],"pi_c":["5","6","1"]}`
	assert.NoError(t, chaincode.VerifyZKProof(proof, 3))
}

func TestRegisterFile_WithValidZKProofStructure(t *testing.T) {
	cc := newCC()
	ctx, _ := newTestContext(t, "GIZLI")

	zkProof := `{"protocol":"groth16","curve":"bn128","pi_a":["1","2","3"],"pi_b":[["1","2"],["3","4"],["0","1"]],"pi_c":["5","6","1"]}`
	err := cc.RegisterFile(ctx, validCIDv0, validSHA256, chaincode.LabelGIZLI,
		"owner1", validTimestamp, zkProof)
	assert.NoError(t, err)
}

// ─── Unused import guard ──────────────────────────────────────────────────────
// Ensure pemEncode is used (it is used via buildTestCert internally)
var _ = pemEncode
