#!/usr/bin/env bash
# Join 3 peer OrgA (vm1) ke votechannel. Peer sudah di-start (P2-6).
# Anchor peer sengaja tidak di-update: tiap peer menarik blok langsung dari
# orderer + gossip intra-org via bootstrap, cukup untuk alur lab ini.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC1091
. ./envVar.sh

BLOCK=../artifacts/channel/channel-artifacts/votechannel.block
[ -f "${BLOCK}" ] || { echo "belum ada ${BLOCK}"; exit 1; }

for N in 1 2 3; do
  setGlobals orga "${N}"
  echo "== join peer${N}.orga.com"
  peer channel join -b "${BLOCK}"
done

setGlobals orga 1
echo "== channel list:"; peer channel list
echo "== getinfo:"; peer channel getinfo -c votechannel
