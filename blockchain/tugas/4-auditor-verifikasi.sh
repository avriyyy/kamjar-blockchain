#!/usr/bin/env bash
# Uji 4 auditor: verifikasi keaslian tiap suara yang sudah masuk (hash IPFS
# vs chain) TANPA dekripsi, plus pastikan tidak ada plaintext pilihan di data
# privat. Daftar pemilih diambil dinamis dari tally sehingga tidak basi.
# ID abstain (dicadangkan untuk demo) boleh dioverride:
#   ./4-auditor-verifikasi.sh [ID-ABSTAIN, default VOTER8]
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC1091
. ../scripts/envVar.sh
# shellcheck disable=SC1091
. ./common.sh
setGlobals orga 1 >/dev/null

ABSTAIN="${1:-VOTER8}"
docker info >/dev/null 2>&1 && DOCK=docker || DOCK="sudo -n docker"

TALLY=$(query_at orga 1 '{"function":"GetResult","Args":[]}')
VOTERS=$(echo "${TALLY}" | jq -r '.receipts[].voterID')
N_OK=0
N=0
while IFS= read -r V; do
  [ -n "${V}" ] || continue
  N=$((N + 1))
  echo "== audit ${V}"
  R=$(voter_pub "${V}")
  CID=$(echo "${R}" | jq -r .cid)
  HASH=$(echo "${R}" | jq -r .hash)
  CONTENT=$(${DOCK} exec ipfs ipfs cat "${CID}")
  H2=$(printf '%s' "${CONTENT}" | sha256sum | cut -d' ' -f1)
  [ "${H2}" = "${HASH}" ] || { echo "HASH ${V} TIDAK COCOK"; exit 1; }
  PRIV=$(query_at orga 1 "{\"function\":\"GetPrivateVote\",\"Args\":[\"${V}\"]}")
  if echo "${PRIV}" | grep -q kandidat; then
    echo "BOCOR: plaintext di data privat ${V}"; exit 1
  fi
  echo "-- ${V}: hash cocok, isi tetap terenkripsi"
  N_OK=$((N_OK + 1))
done <<< "${VOTERS}"

echo "== pastikan ${ABSTAIN} belum memilih (abstain)"
VOTED=$(voter_pub "${ABSTAIN}" | jq -r .voted)
[ "${VOTED}" = "false" ] || { echo "${ABSTAIN} SEHARUSNYA ABSTAIN"; exit 1; }

echo "== partisipasi akhir:"
echo "${TALLY}" | jq '{turnout, counted}'
[ "${N_OK}" = "${N}" ] || exit 1
echo "OK: 4-auditor-verifikasi lolos (${N_OK}/${N} terverifikasi tanpa dekripsi)"
