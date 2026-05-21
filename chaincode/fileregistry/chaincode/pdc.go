package chaincode

import (
	"encoding/json"
	"fmt"

	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

// collectionForLevel returns the PDC collection name for a given classification level.
// Level 1 (HO) has no PDC — stored in public state on ch-restricted.
func collectionForLevel(level int) string {
	switch level {
	case 2:
		return PDCConf
	case 3:
		return PDCSec
	case 4:
		return PDCTopSecret
	default:
		return "" // no PDC for level 1
	}
}

// putPrivateData serialises v and stores it in the appropriate PDC.
func putPrivateData(ctx contractapi.TransactionContextInterface, collection, key string, v interface{}) error {
	bytes, err := json.Marshal(v)
	if err != nil {
		return fmt.Errorf("failed to marshal private data: %w", err)
	}
	return ctx.GetStub().PutPrivateData(collection, key, bytes)
}

// getPrivateFileData retrieves FilePrivateData from the appropriate PDC.
func getPrivateFileData(ctx contractapi.TransactionContextInterface, collection, fileID string) (*FilePrivateData, error) {
	key := KeyPrefixFile + fileID
	bytes, err := ctx.GetStub().GetPrivateData(collection, key)
	if err != nil {
		return nil, fmt.Errorf("failed to get private data: %w", err)
	}
	if bytes == nil {
		return nil, fmt.Errorf("private data for file %q not found in collection %q", fileID, collection)
	}
	var pd FilePrivateData
	if err := json.Unmarshal(bytes, &pd); err != nil {
		return nil, fmt.Errorf("failed to unmarshal private data: %w", err)
	}
	return &pd, nil
}
