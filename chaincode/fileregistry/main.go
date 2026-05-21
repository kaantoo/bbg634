package main

import (
	"log"

	"github.com/bbg677/chaincode/fileregistry/chaincode"
	"github.com/hyperledger/fabric-contract-api-go/contractapi"
)

func main() {
	cc, err := contractapi.NewChaincode(&chaincode.FileRegistryChaincode{})
	if err != nil {
		log.Panicf("Error creating FileRegistry chaincode: %v", err)
	}
	if err := cc.Start(); err != nil {
		log.Panicf("Error starting FileRegistry chaincode: %v", err)
	}
}
