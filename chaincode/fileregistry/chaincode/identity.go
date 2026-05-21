package chaincode

import (
	"fmt"

	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

// getClearanceLevel extracts the numeric clearance level from the caller's X.509 cert.
// The cert must have a custom attribute "clearance" set during enrollment
// (see organizations/scripts/fabric-ca/registerEnroll.sh).
func getClearanceLevel(ctx contractapi.TransactionContextInterface) (int, error) {
	cid := ctx.GetClientIdentity()
	val, found, err := cid.GetAttributeValue("clearance")
	if err != nil {
		return 0, fmt.Errorf("error reading clearance attribute: %w", err)
	}
	if !found {
		return 0, fmt.Errorf("clearance attribute not present in certificate")
	}
	return parseClearanceStr(val)
}

// parseClearanceStr converts a clearance string to numeric level.
func parseClearanceStr(s string) (int, error) {
	switch s {
	case ClearanceHO:
		return 1, nil
	case ClearanceOZEL:
		return 2, nil
	case ClearanceGIZLI:
		return 3, nil
	case ClearanceCOKGIZLI:
		return 4, nil
	default:
		return 0, fmt.Errorf("unknown clearance value %q", s)
	}
}

// getSubmitterMSPID returns the MSP ID of the transaction submitter.
func getSubmitterMSPID(ctx contractapi.TransactionContextInterface) (string, error) {
	mspID, err := ctx.GetClientIdentity().GetMSPID()
	if err != nil {
		return "", fmt.Errorf("failed to get MSP ID: %w", err)
	}
	return mspID, nil
}

// getSubmitterID returns a human-readable caller identity string (MSPID::CN).
func getSubmitterID(ctx contractapi.TransactionContextInterface) string {
	id := ctx.GetClientIdentity()
	mspID, _ := id.GetMSPID()
	cert, err := id.GetX509Certificate()
	if err != nil || cert == nil {
		return mspID
	}
	return fmt.Sprintf("%s::%s", mspID, cert.Subject.CommonName)
}
