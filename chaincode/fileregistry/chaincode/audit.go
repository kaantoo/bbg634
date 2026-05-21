package chaincode

import (
	"encoding/json"
	"fmt"
	"time"

	"github.com/google/uuid"
	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

// writeAuditEntry creates an immutable audit log record on the ledger.
// Stored at composite key: AUDIT~<fileID>~<entryID>
func writeAuditEntry(
	ctx contractapi.TransactionContextInterface,
	fileID, accessorID, action, details string,
) error {
	if details == "" {
		details = "-"
	}
	entryID := uuid.New().String()
	entry := AuditEntry{
		DocType:    DocTypeAudit,
		EntryID:    entryID,
		FileID:     fileID,
		AccessorID: accessorID,
		Action:     action,
		Timestamp:  time.Now().UTC().Format(time.RFC3339),
		TxID:       ctx.GetStub().GetTxID(),
		Details:    details,
	}
	bytes, err := json.Marshal(entry)
	if err != nil {
		return fmt.Errorf("failed to marshal audit entry: %w", err)
	}
	// Composite key so QueryAuditTrail can iterate by fileID
	key, err := ctx.GetStub().CreateCompositeKey(KeyPrefixAudit, []string{fileID, entryID})
	if err != nil {
		return fmt.Errorf("failed to create audit composite key: %w", err)
	}
	return ctx.GetStub().PutState(key, bytes)
}
