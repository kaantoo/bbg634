#!/bin/bash
echo "=== Reinstalling Go 1.21.12 ==="
printf '8516\n' | sudo -S rm -rf /usr/local/go
cd /tmp
wget -q https://go.dev/dl/go1.21.12.linux-amd64.tar.gz
printf '8516\n' | sudo -S tar -C /usr/local -xzf go1.21.12.linux-amd64.tar.gz
printf '8516\n' | sudo -S ln -sf /usr/local/go/bin/go /usr/local/bin/go
printf '8516\n' | sudo -S ln -sf /usr/local/go/bin/gofmt /usr/local/bin/gofmt
go version
