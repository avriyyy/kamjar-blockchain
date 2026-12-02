#!/usr/bin/env bash
# Uji 3 failover: matikan peer1.orga, voting via peer2.orga tetap jalan,
# hidupkan lagi, pastikan peer1 menyusul (turnout=4).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC1091
. ../scripts/envVar.sh
# shellcheck disable=SC1091
. ./common.sh
setGlobals orga 1 >/dev/null

echo "== matikan peer1.orga.com"
docker stop peer1.orga.com >/dev/null

V=VOTER4; CHOICE=kandidat-a
echo "== ${V} coblos ${CHOICE} via peer2.orga (peer1 mati)"
B64=$(encrypt_choice "${CHOICE}")
CID=$(printf '%s' "${B64}" | ipfs_add_stdin)
HASH=$(printf '%s' "${B64}" | sha256sum | cut -d' ' -f1)
invoke3 "{\"function\":\"CastVote\",\"Args\":[\"${V}\", \"${CID}\", \"${HASH}\"]}" \
  "{\"choice\":\"${B64}\"}" 2 | tail -2

echo "== hidupkan lagi peer1.orga.com"
docker start peer1.orga.com >/dev/null
echo "== tunggu peer1.orga.com siap"
for _ in $(seq 1 18); do
  if setGlobals orga 1 >/dev/null \
    && peer channel getinfo -c votechannel >/dev/null 2>&1; then
    break
  fi
  sleep 10
done

echo "== turnout menurut peer1.orga.com:"
T=$(query_at orga 1 '{"function":"GetResult","Args":[]}' | jq -r .turnout)
echo "${T}"
[ "${T}" = 4 ] || { echo "PEER1 BELUM MENYUSUL (turnout=${T})"; exit 1; }
echo "OK: 3-failover lolos"
