#!/bin/bash
# Fabric binary'lerini GitHub'dan direkt indir
set -e

FABRIC_DIR="$HOME/bbg677"
BIN_DIR="$FABRIC_DIR/bin"
mkdir -p "$BIN_DIR"

echo "→ Fabric 2.5.10 indiriliyor..."
cd /tmp
wget -q --show-progress \
  https://github.com/hyperledger/fabric/releases/download/v2.5.10/hyperledger-fabric-linux-amd64-2.5.10.tar.gz \
  -O fabric.tar.gz
tar -xzf fabric.tar.gz
cp bin/* "$BIN_DIR/"
rm -rf bin config fabric.tar.gz
echo "✓ Fabric binary'leri: peer, orderer, configtxgen..."

echo "→ Fabric CA 1.5.12 indiriliyor..."
wget -q --show-progress \
  https://github.com/hyperledger/fabric-ca/releases/download/v1.5.12/hyperledger-fabric-ca-linux-amd64-1.5.12.tar.gz \
  -O fabric-ca.tar.gz
tar -xzf fabric-ca.tar.gz
cp bin/* "$BIN_DIR/"
rm -rf bin fabric-ca.tar.gz
echo "✓ fabric-ca-client kuruldu"

# PATH'e ekle
export PATH="$BIN_DIR:$PATH"
grep -q 'bbg677/bin' ~/.bashrc || echo "export PATH=$HOME/bbg677/bin:\$PATH" >> ~/.bashrc

echo ""
echo "✓ Kontrol:"
peer version 2>&1 | grep "peer:"
fabric-ca-client version 2>&1 | grep "Version:"
echo ""
echo "Fabric binary'leri hazır!"
