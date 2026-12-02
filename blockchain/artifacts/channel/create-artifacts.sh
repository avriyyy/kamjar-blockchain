#!/usr/bin/env bash
# Membuat votechannel.block dari configtx.yaml (profil VoteChannel).
# Dijalankan di vm1 dari folder artifacts/channel (lihat E-Voting.md P2-3/4).
set -euo pipefail

export FABRIC_CFG_PATH="${FABRIC_CFG_PATH:-$(pwd)}"
mkdir -p ./channel-artifacts

configtxgen -profile VoteChannel \
  -outputBlock ./channel-artifacts/votechannel.block \
  -channelID votechannel

echo "OK: channel-artifacts/votechannel.block"
