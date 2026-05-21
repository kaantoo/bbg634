package chaincode

const (
	DocTypeFile  = "FILE"
	DocTypeGrant = "GRANT"
	DocTypeAudit = "AUDIT"

	// STANAG 4774 compatible classification labels (Turkish national adaptation)
	LabelHO       = "HIZMETE-OZEL"
	LabelOZEL     = "OZEL"
	LabelGIZLI    = "GIZLI"
	LabelCOKGIZLI = "COK-GIZLI"

	// Clearance attribute values from X.509 cert (must match registerEnroll.sh)
	ClearanceHO       = "HO"
	ClearanceOZEL     = "OZEL"
	ClearanceGIZLI    = "GIZLI"
	ClearanceCOKGIZLI = "COKGIZLI"

	// Audit actions
	ActionRegister = "REGISTER"
	ActionRead     = "READ"
	ActionDownload = "DOWNLOAD"
	ActionDenied   = "DENIED"
	ActionGrant    = "GRANT"
	ActionRevoke   = "REVOKE"
	ActionVerify   = "VERIFY"

	// Private Data Collection names (must match collections_config.json)
	PDCConf      = "pdc-conf"
	PDCSec       = "pdc-sec"
	PDCTopSecret = "pdc-ts"

	// State key prefixes
	KeyPrefixFile  = "FILE~"
	KeyPrefixGrant = "GRANT~"
	KeyPrefixAudit = "AUDIT~"
)

// FileRecord is stored in public state on the ledger (non-sensitive metadata)
type FileRecord struct {
	DocType      string `json:"docType"`
	FileID       string `json:"fileID"`
	ClassLabel   string `json:"classLabel"`   // STANAG 4774 label e.g. "GIZLI"
	ClassLevel   int    `json:"classLevel"`   // numeric 1-4
	OwnerID      string `json:"ownerID"`
	Timestamp    string `json:"timestamp"`    // RFC3339, caller-provided document timestamp
	RegisteredBy string `json:"registeredBy"` // submitter MSP ID (e.g. Org1MSP)
	RegisteredAt string `json:"registeredAt"` // ledger timestamp (RFC3339)
}

// FilePrivateData stored in PDC — contains sensitive location/integrity data
type FilePrivateData struct {
	FileID  string `json:"fileID"`
	CID     string `json:"cid"`     // IPFS Content ID
	SHA256  string `json:"sha256"`  // SHA-256 hex hash of plaintext content
	ZKProof string `json:"zkProof"` // Groth16 proof JSON (from Phase 4)
}

// AccessGrant represents a time-bounded access permission
type AccessGrant struct {
	DocType       string `json:"docType"`
	GrantID       string `json:"grantID"`
	FileID        string `json:"fileID"`
	GranteeID     string `json:"granteeID"`
	GrantedBy     string `json:"grantedBy"`
	ExpiresAt     string `json:"expiresAt"`               // RFC3339
	Justification string `json:"justification"`           // MANDATORY: need-to-know reason
	GrantedAt     string `json:"grantedAt"`
	Revoked       bool   `json:"revoked"`
	RevokedAt     string `json:"revokedAt,omitempty"`
	RevokeReason  string `json:"revokeReason,omitempty"`
}

// AuditEntry is an immutable audit log record written for every access event
type AuditEntry struct {
	DocType    string `json:"docType"`
	EntryID    string `json:"entryID"`
	FileID     string `json:"fileID"`
	AccessorID string `json:"accessorID"`
	Action     string `json:"action"`             // one of the Action* constants
	Timestamp  string `json:"timestamp"`          // RFC3339
	TxID       string `json:"txID"`               // Fabric transaction ID
	Details    string `json:"details,omitempty"`
}

// FileQueryResult wraps a FileRecord for rich query responses
type FileQueryResult struct {
	Key    string      `json:"key"`
	Record *FileRecord `json:"record"`
}

// AuditQueryResult wraps an AuditEntry for query responses
type AuditQueryResult struct {
	Key    string      `json:"key"`
	Record *AuditEntry `json:"record"`
}
