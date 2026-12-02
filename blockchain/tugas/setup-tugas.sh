#!/usr/bin/env bash
# Setup pemilu: kunci RSA, InitElection, daftar 5 pemilih. Dijalankan di vm1.
# Chaincode evote harus sudah committed (P2-7 lifecycle).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC1091
. ../scripts/envVar.sh
# shellcheck disable=SC1091
. ./common.sh
setGlobals orga 1 >/dev/null

echo "== kunci RSA pemilu (publik untuk pemilih, privat dipegang penyelenggara)"
[ -f election_private.pem ] || openssl genrsa -out election_private.pem 2048
chmod 600 election_private.pem
openssl rsa -pubout -in election_private.pem -out election_public.pem 2>/dev/null

echo "== InitElection"
invoke3 '{"function":"InitElection","Args":["PEMILU-2026","E-Voting Tugas 4"]}' | tail -2

echo "== daftar 5 pemilih"
declare -A NAMA=( [VOTER1]=Budi [VOTER2]=Siti [VOTER3]=Andi [VOTER4]=Dewi [VOTER5]=Rina )
for V in VOTER1 VOTER2 VOTER3 VOTER4 VOTER5; do
  echo "-- ${V} (${NAMA[$V]})"
  invoke3 "{\"function\":\"RegisterVoter\",\"Args\":[\"${V}\",\"${NAMA[$V]}\"]}" | tail -1
done

echo "== hasil awal:"
query_at orga 1 '{"function":"GetResult","Args":[]}'
echo "OK: setup-tugas selesai"
