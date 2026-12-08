# Helper skrip uji e-voting. Di-source oleh setup + skrip 1-4.
# Asumsi: dijalankan di vm1 dari folder tugas/, envVar.sh sudah di-source.

CHANNEL=votechannel
CC_NAME=evote
ORGA_TLS="${CRYPTO}/peerOrganizations/orga.com/peers/peer1.orga.com/tls/ca.crt"
ORGB_TLS="${CRYPTO}/peerOrganizations/orgb.com/peers/peer1.orgb.com/tls/ca.crt"
ORGC_TLS="${CRYPTO}/peerOrganizations/orgc.com/peers/peer1.orgc.com/tls/ca.crt"

# invoke3 "<ctor-JSON>" ["<transient-JSON>"] [peer-orga-ke]
# Invoke dengan endorsement 3 org (wajib oleh policy AND).
invoke3() {
  local CTOR="$1" TRANSIENT="${2:-}" ORGA_NUM="${3:-1}"
  setGlobals orga "${ORGA_NUM}" >/dev/null
  local ORGA_PORT=7051
  [ "${ORGA_NUM}" = 2 ] && ORGA_PORT=8051
  [ "${ORGA_NUM}" = 3 ] && ORGA_PORT=9051
  local T=()
  [ -n "${TRANSIENT}" ] && T=(--transient "${TRANSIENT}")
  peer chaincode invoke -o "${ORDERER_ADDR}" --tls --cafile "${ORDERER_CA}" \
    -C "${CHANNEL}" -n "${CC_NAME}" --waitForEventTimeout 120s \
    --peerAddresses "peer${ORGA_NUM}.orga.com:${ORGA_PORT}" --tlsRootCertFiles "${ORGA_TLS}" \
    --peerAddresses peer1.orgb.com:7051 --tlsRootCertFiles "${ORGB_TLS}" \
    --peerAddresses peer1.orgc.com:7051 --tlsRootCertFiles "${ORGC_TLS}" \
    -c "${CTOR}" "${T[@]}"
}

# query_at <org> <num> "<ctor-JSON>"
query_at() {
  setGlobals "$1" "$2" >/dev/null
  peer chaincode query -C "${CHANNEL}" -n "${CC_NAME}" -c "$3"
}

# Ciphertext (base64) dari pilihan plaintext.
encrypt_choice() { # $1 = pilihan
  printf '%s' "$1" | openssl pkeyutl -encrypt -pubin -inkey election_public.pem | base64 -w0
}

# IPFS add dari stdin -> CID (daemon IPFS lokal vm1).
ipfs_add_stdin() {
  docker exec -i ipfs ipfs add -q
}

voter_pub() { # $1 = voterID -> resi publik JSON
  query_at orga 1 "{\"function\":\"GetVoter\",\"Args\":[\"$1\"]}"
}
