package chaincode

import (
	"fmt"
	"regexp"
	"time"
)

// validateClassLabel checks that the label is one of the STANAG 4774 adapted values.
func validateClassLabel(label string) (int, error) {
	switch label {
	case LabelHO:
		return 1, nil
	case LabelOZEL:
		return 2, nil
	case LabelGIZLI:
		return 3, nil
	case LabelCOKGIZLI:
		return 4, nil
	default:
		return 0, fmt.Errorf("invalid classLabel %q: must be one of %s, %s, %s, %s",
			label, LabelHO, LabelOZEL, LabelGIZLI, LabelCOKGIZLI)
	}
}

// validateSHA256 checks that the hash is a 64-char lowercase hex string.
func validateSHA256(hash string) error {
	matched, _ := regexp.MatchString(`^[0-9a-f]{64}$`, hash)
	if !matched {
		return fmt.Errorf("sha256 must be a 64-char lowercase hex string, got %q", hash)
	}
	return nil
}

// validateCID does a basic sanity check on an IPFS CID.
// Full CID validation is done by the API layer; here we just check non-empty and prefix.
func validateCID(cid string) error {
	if len(cid) < 10 {
		return fmt.Errorf("cid too short: %q", cid)
	}
	// Accept CIDv0 (Qm...) and CIDv1 (bafy...)
	if cid[0] != 'Q' && cid[:4] != "bafy" && cid[:2] != "ba" {
		return fmt.Errorf("cid does not look like a valid IPFS CID: %q", cid)
	}
	return nil
}

// validateRFC3339 checks that a timestamp string is valid RFC3339.
func validateRFC3339(ts string) error {
	_, err := time.Parse(time.RFC3339, ts)
	if err != nil {
		return fmt.Errorf("timestamp %q is not valid RFC3339: %w", ts, err)
	}
	return nil
}

// validateNotEmpty returns an error if any of the named fields is empty.
func validateNotEmpty(fields map[string]string) error {
	for name, val := range fields {
		if val == "" {
			return fmt.Errorf("field %q is required and cannot be empty", name)
		}
	}
	return nil
}
