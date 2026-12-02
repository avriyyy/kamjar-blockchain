#!/usr/bin/env bash
# Join 3 peer OrgB (vm2) ke votechannel. Peer sudah di-start (P2-6).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC1091
. ./envVar.sh

BLOCK=../artifacts/channel/channel-artifacts/votechannel.block
[ -f "${BLOCK}" ] || { echo "belum ada ${BLOCK}"; exit 1; }

for N in 1 2 3; do
  setGlobals orgb "${N}"
  echo "== join peer${N}.orgb.com"
  peer channel join -b "${BLOCK}"
done

setGlobals orgb 1
echo "== channel list:"; peer channel list
echo "== getinfo:"; peer channel getinfo -c votechannel
