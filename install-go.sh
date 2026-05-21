#!/bin/bash
echo "=== Installing Go 1.22 ==="
cd /tmp
wget -q https://go.dev/dl/go1.22.5.linux-amd64.tar.gz
printf '8516\n' | sudo -S tar -C /usr/local -xzf go1.22.5.linux-amd64.tar.gz
printf '8516\n' | sudo -S ln -sf /usr/local/go/bin/go /usr/local/bin/go
printf '8516\n' | sudo -S ln -sf /usr/local/go/bin/gofmt /usr/local/bin/gofmt

go version
echo "Go installed!"
