package chaincode

import (
	"encoding/json"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

// FileRegistryChaincode implements the smart contract for defense document management.
type FileRegistryChaincode struct {
	contractapi.Contract
}

// RegisterFile registers a new classified document on the ledger.
// Parameters:
//   - cid:        IPFS Content Identifier
//   - sha256Hash: SHA-256 hex hash of plaintext content (64 lowercase hex chars)
//   - classLabel: STANAG 4774 classification label (e.g. "GIZLI")
//   - ownerID:    document owner identifier (e.g. unit or person ID)
//   - timestamp:  RFC3339 document timestamp (caller-provided, represents doc date)
//   - zkProof:    Groth16 proof JSON or "DEMO_BYPASS" for Phase 3
func (c *FileRegistryChaincode) RegisterFile(
	ctx contractapi.TransactionContextInterface,
	fileID, cid, sha256Hash, classLabel, ownerID, timestamp, zkProof string,
) error {
	// 1. Validate all inputs
	if err := validateNotEmpty(map[string]string{
		"fileID":     fileID,
		"cid":        cid,
		"sha256Hash": sha256Hash,
		"classLabel": classLabel,
		"ownerID":    ownerID,
		"timestamp":  timestamp,
		"zkProof":    zkProof,
	}); err != nil {
		return err
	}
	if err := validateSHA256(sha256Hash); err != nil {
		return err
	}
	if err := validateCID(cid); err != nil {
		return err
	}
	if err := validateRFC3339(timestamp); err != nil {
		return err
	}

	// 2. Validate classification label → numeric level
	classLevel, err := validateClassLabel(classLabel)
	if err != nil {
		return err
	}

	// 3. Get submitter clearance
	callerLevel, err := getClearanceLevel(ctx)
	if err != nil {
		return fmt.Errorf("failed to determine caller clearance: %w", err)
	}

	// 4. Clearance check: caller must have at least the file's classification level
	if callerLevel < classLevel {
		_ = writeAuditEntry(ctx, "UNKNOWN", getSubmitterID(ctx), ActionDenied,
			fmt.Sprintf("insufficient clearance to register %s document (caller level %d < required %d)",
				classLabel, callerLevel, classLevel))
		return fmt.Errorf("insufficient clearance: caller level %d is below required level %d for %s",
			callerLevel, classLevel, classLabel)
	}

	// 5. Verify ZKP
	if err := VerifyZKProof(zkProof, classLevel); err != nil {
		return fmt.Errorf("ZKP verification failed: %w", err)
	}

	// 6. Check for duplicate fileID
	existing, err := ctx.GetStub().GetState(KeyPrefixFile + fileID)
	if err != nil {
		return fmt.Errorf("failed to check duplicate fileID: %w", err)
	}
	if existing != nil {
		return fmt.Errorf("file with ID %q already exists", fileID)
	}

	// 7. Check for duplicate CID: iterate existing FILE~ keys and compare CID in private data
	//    For public records (level 1), CID is in the public private-data-like state key FILE_PD~<fileID>.
	//    We store public-level private data under a separate key to keep the interface uniform.
	//    Duplicate check: scan all FileRecords and check their associated CID.
	existingFileID, err := c.findFileByCID(ctx, cid)
	if err != nil {
		return fmt.Errorf("failed to check duplicate CID: %w", err)
	}
	if existingFileID != "" {
		return fmt.Errorf("file with CID %q already registered as fileID %s", cid, existingFileID)
	}

	// 8. Build and store FileRecord in public state
	mspID, err := getSubmitterMSPID(ctx)
	if err != nil {
		return err
	}
	now := time.Now().UTC().Format(time.RFC3339)
	record := FileRecord{
		DocType:      DocTypeFile,
		FileID:       fileID,
		ClassLabel:   classLabel,
		ClassLevel:   classLevel,
		OwnerID:      ownerID,
		Timestamp:    timestamp,
		RegisteredBy: mspID,
		RegisteredAt: now,
	}
	recordBytes, err := json.Marshal(record)
	if err != nil {
		return fmt.Errorf("failed to marshal FileRecord: %w", err)
	}
	if err := ctx.GetStub().PutState(KeyPrefixFile+fileID, recordBytes); err != nil {
		return fmt.Errorf("failed to store FileRecord: %w", err)
	}

	// 9. Store FilePrivateData
	pd := FilePrivateData{
		FileID:  fileID,
		CID:     cid,
		SHA256:  sha256Hash,
		ZKProof: zkProof,
	}
	collection := collectionForLevel(classLevel)
	if collection != "" {
		// Level 2-4: store in PDC
		pdKey := KeyPrefixFile + fileID
		if err := putPrivateData(ctx, collection, pdKey, pd); err != nil {
			return fmt.Errorf("failed to store FilePrivateData in PDC %q: %w", collection, err)
		}
	} else {
		// Level 1 (HO): store CID+SHA256 in public state under a separate key
		pdBytes, err := json.Marshal(pd)
		if err != nil {
			return fmt.Errorf("failed to marshal HO FilePrivateData: %w", err)
		}
		hoKey := "FILE_PD~" + fileID
		if err := ctx.GetStub().PutState(hoKey, pdBytes); err != nil {
			return fmt.Errorf("failed to store HO FilePrivateData: %w", err)
		}
	}

	// 10. Write audit entry
	return writeAuditEntry(ctx, fileID, getSubmitterID(ctx), ActionRegister, classLabel)
}

// findFileByCID scans all FileRecords and checks their associated CID.
// Returns the fileID if found, empty string if not found.
func (c *FileRegistryChaincode) findFileByCID(
	ctx contractapi.TransactionContextInterface,
	targetCID string,
) (string, error) {
	// Iterate all file records
	startKey := KeyPrefixFile + "0"
	endKey := KeyPrefixFile + "~"
	iter, err := ctx.GetStub().GetStateByRange(startKey, endKey)
	if err != nil {
		return "", fmt.Errorf("failed to start file range query: %w", err)
	}
	defer iter.Close()

	for iter.HasNext() {
		kv, err := iter.Next()
		if err != nil {
			return "", fmt.Errorf("failed to iterate file records: %w", err)
		}
		var rec FileRecord
		if err := json.Unmarshal(kv.Value, &rec); err != nil {
			continue
		}
		// For level 1, check public PD key
		if rec.ClassLevel == 1 {
			hoKey := "FILE_PD~" + rec.FileID
			pdBytes, err := ctx.GetStub().GetState(hoKey)
			if err != nil || pdBytes == nil {
				continue
			}
			var pd FilePrivateData
			if err := json.Unmarshal(pdBytes, &pd); err != nil {
				continue
			}
			if pd.CID == targetCID {
				return rec.FileID, nil
			}
		}
		// For level 2-4, we cannot peek into PDC from here without proper org membership.
		// The duplicate check is best-effort for public records; PDC duplicates are
		// prevented by the CID being deterministic via IPFS content addressing.
		// A future enhancement can use PDC hash queries.
	}
	return "", nil
}

// GrantAccess grants time-bounded access to a file for a specific user/entity.
// Parameters:
//   - fileID:        the file to grant access to
//   - granteeID:     identity to grant access to (e.g. "Org2MSP::alice")
//   - expiresAt:     RFC3339 expiry timestamp (must be in the future)
//   - justification: MANDATORY need-to-know reason
func (c *FileRegistryChaincode) GrantAccess(
	ctx contractapi.TransactionContextInterface,
	fileID, granteeID, expiresAt, justification string,
) error {
	// 1. Validate required fields
	if err := validateNotEmpty(map[string]string{
		"fileID":        fileID,
		"granteeID":     granteeID,
		"expiresAt":     expiresAt,
		"justification": justification,
	}); err != nil {
		return err
	}

	// 2. Validate expiresAt is RFC3339 and in the future
	expTime, err := time.Parse(time.RFC3339, expiresAt)
	if err != nil {
		return fmt.Errorf("expiresAt %q is not valid RFC3339: %w", expiresAt, err)
	}
	if !expTime.After(time.Now().UTC()) {
		return fmt.Errorf("expiresAt %q must be in the future", expiresAt)
	}

	// 3. Get the FileRecord — verify it exists
	record, err := c.getFileRecord(ctx, fileID)
	if err != nil {
		return err
	}

	// 4. Get submitter clearance — must be >= file's classLevel to grant access
	callerLevel, err := getClearanceLevel(ctx)
	if err != nil {
		return fmt.Errorf("failed to determine caller clearance: %w", err)
	}
	if callerLevel < record.ClassLevel {
		return fmt.Errorf("insufficient clearance: caller level %d cannot grant access to level-%d file %s",
			callerLevel, record.ClassLevel, fileID)
	}

	// 5. Check no existing active (non-revoked, non-expired) grant for same (fileID, granteeID)
	activeGrantID, err := c.findActiveGrant(ctx, fileID, granteeID)
	if err != nil {
		return fmt.Errorf("failed to check existing grants: %w", err)
	}
	if activeGrantID != "" {
		return fmt.Errorf("active grant %s already exists for file %s grantee %s",
			activeGrantID, fileID, granteeID)
	}

	// 6. Build and store AccessGrant
	grantID := uuid.New().String()
	now := time.Now().UTC().Format(time.RFC3339)
	grant := AccessGrant{
		DocType:       DocTypeGrant,
		GrantID:       grantID,
		FileID:        fileID,
		GranteeID:     granteeID,
		GrantedBy:     getSubmitterID(ctx),
		ExpiresAt:     expiresAt,
		Justification: justification,
		GrantedAt:     now,
		Revoked:       false,
	}
	grantBytes, err := json.Marshal(grant)
	if err != nil {
		return fmt.Errorf("failed to marshal AccessGrant: %w", err)
	}
	grantKey := KeyPrefixGrant + grantID
	if err := ctx.GetStub().PutState(grantKey, grantBytes); err != nil {
		return fmt.Errorf("failed to store AccessGrant: %w", err)
	}

	// 7. Write audit entry
	return writeAuditEntry(ctx, fileID, getSubmitterID(ctx), ActionGrant,
		fmt.Sprintf("grantee=%s expiresAt=%s justification=%s", granteeID, expiresAt, justification))
}

// VerifyIntegrity verifies the SHA-256 hash of a file against its stored value.
// Returns true if the hashes match, false otherwise.
func (c *FileRegistryChaincode) VerifyIntegrity(
	ctx contractapi.TransactionContextInterface,
	fileID, providedHash string,
) (bool, error) {
	// 1. Get FileRecord from public state
	record, err := c.getFileRecord(ctx, fileID)
	if err != nil {
		return false, err
	}

	// 2. Get FilePrivateData from appropriate PDC or public state
	var storedHash string
	collection := collectionForLevel(record.ClassLevel)
	if collection != "" {
		pd, err := getPrivateFileData(ctx, collection, fileID)
		if err != nil {
			return false, fmt.Errorf("failed to retrieve private data for file %s: %w", fileID, err)
		}
		storedHash = pd.SHA256
	} else {
		// Level 1 (HO): retrieve from public state
		hoKey := "FILE_PD~" + fileID
		pdBytes, err := ctx.GetStub().GetState(hoKey)
		if err != nil {
			return false, fmt.Errorf("failed to get HO private data for file %s: %w", fileID, err)
		}
		if pdBytes == nil {
			return false, fmt.Errorf("HO file data not found for fileID %s", fileID)
		}
		var pd FilePrivateData
		if err := json.Unmarshal(pdBytes, &pd); err != nil {
			return false, fmt.Errorf("failed to unmarshal HO private data: %w", err)
		}
		storedHash = pd.SHA256
	}

	// 3. Compare hashes (case-insensitive)
	match := strings.EqualFold(storedHash, providedHash)

	// 4. Write audit entry
	matchStr := "false"
	if match {
		matchStr = "true"
	}
	if err := writeAuditEntry(ctx, fileID, getSubmitterID(ctx), ActionVerify,
		fmt.Sprintf("match=%s", matchStr)); err != nil {
		// Non-fatal: log error but return integrity result
		_ = err
	}

	// 5. Return match result
	return match, nil
}

// LogAccess records an access event for a file in the audit trail.
// Parameters:
//   - fileID:     the file being accessed
//   - accessorID: identity of the accessor
//   - action:     one of READ, DOWNLOAD, DENIED, etc.
func (c *FileRegistryChaincode) LogAccess(
	ctx contractapi.TransactionContextInterface,
	fileID, accessorID, action string,
) error {
	// 1. Validate required fields
	if err := validateNotEmpty(map[string]string{
		"fileID":     fileID,
		"accessorID": accessorID,
		"action":     action,
	}); err != nil {
		return err
	}

	// 2. Validate action is one of the known ActionXxx constants
	if err := validateAction(action); err != nil {
		return err
	}

	// 3. Verify FileRecord exists
	if _, err := c.getFileRecord(ctx, fileID); err != nil {
		return err
	}

	// 4. Write audit entry
	return writeAuditEntry(ctx, fileID, accessorID, action, "")
}

// RevokeAccess revokes an active access grant for a file.
// Parameters:
//   - fileID:    the file whose grant is being revoked
//   - granteeID: the grantee whose access is being revoked
//   - reason:    MANDATORY revocation reason
func (c *FileRegistryChaincode) RevokeAccess(
	ctx contractapi.TransactionContextInterface,
	fileID, granteeID, reason string,
) error {
	// 1. Validate required fields (reason is MANDATORY)
	if err := validateNotEmpty(map[string]string{
		"fileID":    fileID,
		"granteeID": granteeID,
		"reason":    reason,
	}); err != nil {
		return err
	}

	// 2. Find the active grant for (fileID, granteeID)
	activeGrantID, err := c.findActiveGrant(ctx, fileID, granteeID)
	if err != nil {
		return fmt.Errorf("failed to search for active grant: %w", err)
	}
	if activeGrantID == "" {
		return fmt.Errorf("no active grant found for file %s and grantee %s", fileID, granteeID)
	}

	// 3. Retrieve the grant record
	grantKey := KeyPrefixGrant + activeGrantID
	grantBytes, err := ctx.GetStub().GetState(grantKey)
	if err != nil {
		return fmt.Errorf("failed to retrieve grant %s: %w", activeGrantID, err)
	}
	var grant AccessGrant
	if err := json.Unmarshal(grantBytes, &grant); err != nil {
		return fmt.Errorf("failed to unmarshal grant %s: %w", activeGrantID, err)
	}

	// 4. Set revocation fields
	now := time.Now().UTC().Format(time.RFC3339)
	grant.Revoked = true
	grant.RevokedAt = now
	grant.RevokeReason = reason

	// 5. Put updated grant back to state
	updatedBytes, err := json.Marshal(grant)
	if err != nil {
		return fmt.Errorf("failed to marshal updated grant: %w", err)
	}
	if err := ctx.GetStub().PutState(grantKey, updatedBytes); err != nil {
		return fmt.Errorf("failed to store revoked grant: %w", err)
	}

	// 6. Write audit entry
	return writeAuditEntry(ctx, fileID, getSubmitterID(ctx), ActionRevoke,
		fmt.Sprintf("grantee=%s reason=%s", granteeID, reason))
}

// QueryFilesByOwner returns all FileRecords belonging to a given owner.
func (c *FileRegistryChaincode) QueryFilesByOwner(
	ctx contractapi.TransactionContextInterface,
	ownerID string,
) ([]*FileQueryResult, error) {
	if ownerID == "" {
		return nil, fmt.Errorf("ownerID is required")
	}

	startKey := KeyPrefixFile + "0"
	endKey := KeyPrefixFile + "~"
	iter, err := ctx.GetStub().GetStateByRange(startKey, endKey)
	if err != nil {
		return nil, fmt.Errorf("failed to start file range query: %w", err)
	}
	defer iter.Close()

	var results []*FileQueryResult
	for iter.HasNext() {
		kv, err := iter.Next()
		if err != nil {
			return nil, fmt.Errorf("failed to iterate file records: %w", err)
		}
		var rec FileRecord
		if err := json.Unmarshal(kv.Value, &rec); err != nil {
			continue // skip malformed records
		}
		if rec.OwnerID == ownerID {
			results = append(results, &FileQueryResult{
				Key:    kv.Key,
				Record: &rec,
			})
		}
	}
	if results == nil {
		results = []*FileQueryResult{}
	}
	return results, nil
}

// QueryAuditTrail returns all audit entries for a given file.
func (c *FileRegistryChaincode) QueryAuditTrail(
	ctx contractapi.TransactionContextInterface,
	fileID string,
) ([]*AuditQueryResult, error) {
	if fileID == "" {
		return nil, fmt.Errorf("fileID is required")
	}

	iter, err := ctx.GetStub().GetStateByPartialCompositeKey(KeyPrefixAudit, []string{fileID})
	if err != nil {
		return nil, fmt.Errorf("failed to query audit trail for file %s: %w", fileID, err)
	}
	defer iter.Close()

	var results []*AuditQueryResult
	for iter.HasNext() {
		kv, err := iter.Next()
		if err != nil {
			return nil, fmt.Errorf("failed to iterate audit entries: %w", err)
		}
		var entry AuditEntry
		if err := json.Unmarshal(kv.Value, &entry); err != nil {
			continue // skip malformed entries
		}
		results = append(results, &AuditQueryResult{
			Key:    kv.Key,
			Record: &entry,
		})
	}
	if results == nil {
		results = []*AuditQueryResult{}
	}
	return results, nil
}

// GetFile returns the public FileRecord for a given fileID.
func (c *FileRegistryChaincode) GetFile(
	ctx contractapi.TransactionContextInterface,
	fileID string,
) (*FileRecord, error) {
	return c.getFileRecord(ctx, fileID)
}

// ─── internal helpers ────────────────────────────────────────────────────────

// getFileRecord retrieves and unmarshals a FileRecord from public state.
func (c *FileRegistryChaincode) getFileRecord(
	ctx contractapi.TransactionContextInterface,
	fileID string,
) (*FileRecord, error) {
	if fileID == "" {
		return nil, fmt.Errorf("fileID is required")
	}
	bytes, err := ctx.GetStub().GetState(KeyPrefixFile + fileID)
	if err != nil {
		return nil, fmt.Errorf("failed to get file record for %s: %w", fileID, err)
	}
	if bytes == nil {
		return nil, fmt.Errorf("file %q not found", fileID)
	}
	var rec FileRecord
	if err := json.Unmarshal(bytes, &rec); err != nil {
		return nil, fmt.Errorf("failed to unmarshal file record %s: %w", fileID, err)
	}
	return &rec, nil
}

// findActiveGrant searches for a non-revoked, non-expired grant for (fileID, granteeID).
// Returns the grantID if found, empty string if not found.
func (c *FileRegistryChaincode) findActiveGrant(
	ctx contractapi.TransactionContextInterface,
	fileID, granteeID string,
) (string, error) {
	startKey := KeyPrefixGrant + "0"
	endKey := KeyPrefixGrant + "~"
	iter, err := ctx.GetStub().GetStateByRange(startKey, endKey)
	if err != nil {
		return "", fmt.Errorf("failed to start grant range query: %w", err)
	}
	defer iter.Close()

	now := time.Now().UTC()
	for iter.HasNext() {
		kv, err := iter.Next()
		if err != nil {
			return "", fmt.Errorf("failed to iterate grants: %w", err)
		}
		var grant AccessGrant
		if err := json.Unmarshal(kv.Value, &grant); err != nil {
			continue
		}
		if grant.FileID != fileID || grant.GranteeID != granteeID {
			continue
		}
		if grant.Revoked {
			continue
		}
		expTime, err := time.Parse(time.RFC3339, grant.ExpiresAt)
		if err != nil {
			continue
		}
		if !expTime.After(now) {
			continue // expired
		}
		return grant.GrantID, nil
	}
	return "", nil
}

// validateAction checks that the action is one of the known constants.
func validateAction(action string) error {
	switch action {
	case ActionRegister, ActionRead, ActionDownload, ActionDenied,
		ActionGrant, ActionRevoke, ActionVerify:
		return nil
	default:
		return fmt.Errorf("unknown action %q: must be one of REGISTER, READ, DOWNLOAD, DENIED, GRANT, REVOKE, VERIFY", action)
	}
}
