#!/usr/bin/env bash
# Uji 2 gossip sync: VOTER2+VOTER3 coblos, lalu pastikan 9/9 peer setuju.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC1091
. ../scripts/envVar.sh
# shellcheck disable=SC1091
. ./common.sh
setGlobals orga 1 >/dev/null

cast() { # $1 voter, $2 pilihan
  local B64 CID HASH
  B64=$(encrypt_choice "$2")
  CID=$(printf '%s' "${B64}" | ipfs_add_stdin)
  HASH=$(printf '%s' "${B64}" | sha256sum | cut -d' ' -f1)
  echo "-- $1 -> $2 (CID=${CID})"
  invoke3 "{\"function\":\"CastVote\",\"Args\":[\"$1\", \"${CID}\", \"${HASH}\"]}" \
    "{\"choice\":\"${B64}\"}" | tail -1
}

cast VOTER2 kandidat-b
cast VOTER3 kandidat-c

EXPECTED=3
echo "== tunggu 9 peer di turnout=${EXPECTED}"
OK=0
for _ in $(seq 1 18); do
  OK=1
  for ORG in orga orgb orgc; do
    for N in 1 2 3; do
      T=$(query_at "${ORG}" "${N}" '{"function":"GetResult","Args":[]}' \
        | jq -r .turnout 2>/dev/null || echo X)
      [ "${T}" = "${EXPECTED}" ] || OK=0
    done
  done
  [ "${OK}" = 1 ] && break
  sleep 10
done
[ "${OK}" = 1 ] || { echo "GOSSIP BELUM SINKRON"; exit 1; }
echo "OK: 2-gossip-sync lolos (9/9 peer turnout=${EXPECTED})"
