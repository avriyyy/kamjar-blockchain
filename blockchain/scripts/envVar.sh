# Helper endpoint untuk peer CLI. CARA PAKAI: . ./envVar.sh (di-source!), lalu:
#   setGlobals orga 1   # peer1 OrgA (VM1)
#   setGlobals orgb 2   # peer2 OrgB (VM2)
#   setGlobals orgc 3   # peer3 OrgC (VM3)
# Sesudah itu variabel CORE_PEER_* + ORDERER_* siap untuk perintah peer/osnadmin.
# CATATAN: harus di-source (". ./envVar.sh"), bukan dieksekusi, supaya
# fungsi setGlobals dan variabelnya tinggal di shell pemanggil.

FABRIC_BASE="${FABRIC_BASE:-/home/ubuntu/fab/blockchain}"
CRYPTO="${CRYPTO:-$FABRIC_BASE/artifacts/channel/crypto-config}"
export FABRIC_CFG_PATH="${FABRIC_CFG_PATH:-$HOME/fabric/config}"
CHANNEL_ARTIFACTS="$FABRIC_BASE/artifacts/channel/channel-artifacts"
ORDERER_CA="$CRYPTO/ordererOrganizations/orgorderer.com/orderers/orderer1.orgorderer.com/tls/ca.crt"
ORDERER_ADDR="orderer1.orgorderer.com:7050"

setGlobals() {
  local ORG="${1:?pakai: setGlobals orga|orgb|orgc [1|2|3]}"
  local NUM="${2:-1}"
  local MSID DOMAIN
  case "${ORG}" in
    orga) MSID=OrgA; DOMAIN=orga ;;
    orgb) MSID=OrgB; DOMAIN=orgb ;;
    orgc) MSID=OrgC; DOMAIN=orgc ;;
    *) echo "org tidak dikenal: ${ORG}"; return 1 ;;
  esac
  local PORT=7051
  [ "${NUM}" = 2 ] && PORT=8051
  [ "${NUM}" = 3 ] && PORT=9051
  local PEER="peer${NUM}.${DOMAIN}.com"
  export CORE_PEER_LOCALMSPID="${MSID}"
  export CORE_PEER_TLS_ENABLED=true
  export CORE_PEER_TLS_ROOTCERT_FILE="${CRYPTO}/peerOrganizations/${DOMAIN}.com/peers/${PEER}/tls/ca.crt"
  export CORE_PEER_MSPCONFIGPATH="${CRYPTO}/peerOrganizations/${DOMAIN}.com/users/Admin@${DOMAIN}.com/msp"
  export CORE_PEER_ADDRESS="${PEER}:${PORT}"
  export ORDERER_CA ORDERER_ADDR
  echo ">> ${MSID} ${PEER} (${PORT})"
}
