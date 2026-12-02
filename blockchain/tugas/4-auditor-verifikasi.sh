#!/usr/bin/env bash
# Uji 4 auditor: verifikasi keaslian tiap suara (hash IPFS vs chain) TANPA dekripsi,
# plus pastikan tidak ada plaintext pilihan di data privat. VOTER5 abstain.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC1091
. ../scripts/envVar.sh
# shellcheck disable=SC1091
. ./common.sh
setGlobals orga 1 >/dev/null

N_OK=0
for V in VOTER1 VOTER2 VOTER3 VOTER4; do
  echo "== audit ${V}"
  R=$(voter_pub "${V}")
  CID=$(echo "${R}" | jq -r .cid)
  HASH=$(echo "${R}" | jq -r .hash)
  CONTENT=$(docker exec ipfs ipfs cat "${CID}")
  H2=$(printf '%s' "${CONTENT}" | sha256sum | cut -d' ' -f1)
  [ "${H2}" = "${HASH}" ] || { echo "HASH ${V} TIDAK COCOK"; exit 1; }
  PRIV=$(query_at orga 1 "{\"function\":\"GetPrivateVote\",\"Args\":[\"${V}\"]}")
  if echo "${PRIV}" | grep -q kandidat; then
    echo "BOCOR: plaintext di data privat ${V}"; exit 1
  fi
  echo "-- ${V}: hash cocok, isi tetap terenkripsi"
  N_OK=$((N_OK + 1))
done

echo "== pastikan VOTER5 belum memilih (abstain)"
VOTED=$(voter_pub VOTER5 | jq -r .voted)
[ "${VOTED}" = "false" ] || { echo "VOTER5 SEHARUSNYA ABSTAIN"; exit 1; }

echo "== partisipasi akhir:"
query_at orga 1 '{"function":"GetResult","Args":[]}'
[ "${N_OK}" = 4 ] || exit 1
echo "OK: 4-auditor-verifikasi lolos (${N_OK}/4 terverifikasi tanpa dekripsi)"
