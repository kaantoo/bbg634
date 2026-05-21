#!/bin/bash
printf '8516\n' | sudo -S bash -c 'echo "127.0.0.1 ca_orderer" >> /etc/hosts'
printf '8516\n' | sudo -S bash -c 'echo "127.0.0.1 ca_org1" >> /etc/hosts'
printf '8516\n' | sudo -S bash -c 'echo "127.0.0.1 ca_org2" >> /etc/hosts'
printf '8516\n' | sudo -S bash -c 'echo "127.0.0.1 ca_org3" >> /etc/hosts'
echo "Done:"
grep ca_ /etc/hosts
