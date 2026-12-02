#!/usr/bin/env bash
# Join 3 orderer (vm3) ke votechannel via osnadmin. Orderer sudah di-start (P2-5).
# votechannel.block sudah ada (dibuat di vm1, disalin ke vm3 di P2-3/4).
set -euo pipefail
export FABRIC_CFG_PATH="${FABRIC_CFG_PATH:-$HOME/fabric/config}"

FABRIC_BASE=/home/ubuntu/fab/blockchain
BLOCK=$FABRIC_BASE/artifacts/channel/channel-artifacts/votechannel.block
CRYPTO=$FABRIC_BASE/artifacts/channel/crypto-config
ADMIN_MSP=$CRYPTO/ordererOrganizations/orgorderer.com/users/Admin@orgorderer.com/msp
TLS_CA=$CRYPTO/ordererOrganizations/orgorderer.com/orderers/orderer1.orgorderer.com/tls/ca.crt

[ -f "${BLOCK}" ] || { echo "belum ada ${BLOCK}: selesaikan P2-3/4 dulu"; exit 1; }
CLIENT_CERT="${ADMIN_MSP}/signcerts/cert.pem"
CLIENT_KEY=$(ls "${ADMIN_MSP}"/keystore/*_sk | head -1)
[ -f "${CLIENT_KEY}" ] || { echo "admin key orderer tidak ketemu"; exit 1; }

for N in 1 2 3; do
  PORT=9443; [ "${N}" = 2 ] && PORT=9444; [ "${N}" = 3 ] && PORT=9445
  echo "== join orderer${N} (admin localhost:${PORT})"
  osnadmin channel join --channelID votechannel --config-block "${BLOCK}" \
    -o "localhost:${PORT}" \
    --ca-file "${TLS_CA}" \
    --client-cert "${CLIENT_CERT}" --client-key "${CLIENT_KEY}"
done

echo "== daftar channel per orderer"
for N in 1 2 3; do
  PORT=9443; [ "${N}" = 2 ] && PORT=9444; [ "${N}" = 3 ] && PORT=9445
  echo "-- orderer${N}:"
  osnadmin channel list -o "localhost:${PORT}" \
    --ca-file "${TLS_CA}" \
    --client-cert "${CLIENT_CERT}" --client-key "${CLIENT_KEY}"
done
