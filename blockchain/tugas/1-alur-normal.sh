#!/usr/bin/env bash
# Uji 1 alur normal: VOTER1 coblos, cek resi publik + data privat + dekripsi.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC1091
. ../scripts/envVar.sh
# shellcheck disable=SC1091
. ./common.sh
setGlobals orga 1 >/dev/null

V=VOTER1; CHOICE=kandidat-a
echo "== ${V} coblos ${CHOICE} (RSA -> IPFS -> chain)"
B64=$(encrypt_choice "${CHOICE}")
CID=$(printf '%s' "${B64}" | ipfs_add_stdin)
HASH=$(printf '%s' "${B64}" | sha256sum | cut -d' ' -f1)
echo "CID=${CID}"
echo "HASH=${HASH}"
invoke3 "{\"function\":\"CastVote\",\"Args\":[\"${V}\", \"${CID}\", \"${HASH}\"]}" \
  "{\"choice\":\"${B64}\"}" | tail -2

echo "== resi publik ${V}:"
voter_pub "${V}"

echo "== data privat ${V} (ciphertext base64):"
PRIV=$(query_at orga 1 "{\"function\":\"GetPrivateVote\",\"Args\":[\"${V}\"]}")
echo "${PRIV}"

echo "== uji keterpulihan oleh pemegang kunci privat:"
GOT=$(echo "${PRIV}" | base64 -d | openssl pkeyutl -decrypt -inkey election_private.pem)
echo "${GOT}"
[ "${GOT}" = "${CHOICE}" ] || { echo "DEKRIPSI TIDAK COCOK"; exit 1; }
echo "OK: 1-alur-normal lolos"
