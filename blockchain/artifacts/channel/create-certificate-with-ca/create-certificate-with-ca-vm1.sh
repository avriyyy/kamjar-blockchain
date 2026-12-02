#!/usr/bin/env bash
# Enroll sertifikat OrgA (penyelenggara) dari CA di vm1.
# Pakai: ./create-certificate-with-ca-vm1.sh <IP_PUBLIK_VM1>
# CA (ca.orga.com:7054) harus sudah hidup (P1-11).
set -euo pipefail

VMIP="${1:?pakai: $0 <IP_PUBLIK_VM1>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORG=orga
MSPID=OrgA
CA_NAME=ca.orga.com
CA_PORT=7054
CA_URL="https://${CA_NAME}:${CA_PORT}"
LOCAL_URL="https://localhost:${CA_PORT}"
TLS_CERT="${SCRIPT_DIR}/${CA_NAME}/tls-cert.pem"
OUT="${SCRIPT_DIR}/../crypto-config/peerOrganizations/${ORG}.com"
ADMIN_DST="${OUT}/users/Admin@${ORG}.com/msp"

command -v fabric-ca-client >/dev/null || { echo "fabric-ca-client tidak ada di PATH"; exit 1; }
[ -f "${TLS_CERT}" ] || { echo "tidak ada ${TLS_CERT}: CA belum hidup?"; exit 1; }

echo "== enroll bootstrap admin ${MSPID}"
fabric-ca-client enroll -u "https://admin:adminpw@${LOCAL_URL#https://}" \
  --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
  --mspdir "${ADMIN_DST}" >/dev/null

export FABRIC_CA_CLIENT_HOME="${OUT}/users/Admin@${ORG}.com"
echo "== affiliation ${ORG}"
fabric-ca-client affiliation add "${ORG}" -u "${LOCAL_URL}" --tls.certfiles "${TLS_CERT}" >/dev/null 2>&1 || \
  echo "(afiliasi ${ORG} sudah ada, lanjut)"

echo "== register peer, user, admin ${MSPID}"
fabric-ca-client register --caname "${CA_NAME}" --id.name peer1 --id.secret peer1pw -u "${LOCAL_URL}" \
  --id.type peer --id.affiliation "${ORG}" --tls.certfiles "${TLS_CERT}" >/dev/null
fabric-ca-client register --caname "${CA_NAME}" --id.name peer2 --id.secret peer2pw -u "${LOCAL_URL}" \
  --id.type peer --id.affiliation "${ORG}" --tls.certfiles "${TLS_CERT}" >/dev/null
fabric-ca-client register --caname "${CA_NAME}" --id.name peer3 --id.secret peer3pw -u "${LOCAL_URL}" \
  --id.type peer --id.affiliation "${ORG}" --tls.certfiles "${TLS_CERT}" >/dev/null
fabric-ca-client register --caname "${CA_NAME}" --id.name user1 --id.secret user1pw -u "${LOCAL_URL}" \
  --id.type client --id.affiliation "${ORG}" --tls.certfiles "${TLS_CERT}" >/dev/null
fabric-ca-client register --caname "${CA_NAME}" --id.name "${ORG}admin" --id.secret "${ORG}adminpw" -u "${LOCAL_URL}" \
  --id.type admin --id.affiliation "${ORG}" --tls.certfiles "${TLS_CERT}" >/dev/null

echo "== enroll user1 + ${ORG}admin"
fabric-ca-client enroll -u "https://user1:user1pw@${LOCAL_URL#https://}" \
  --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
  --mspdir "${OUT}/users/User1@${ORG}.com/msp" >/dev/null
rm -rf "${OUT}/users/Admin@${ORG}.com"
fabric-ca-client enroll -u "https://${ORG}admin:${ORG}adminpw@${LOCAL_URL#https://}" \
  --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
  --mspdir "${OUT}/users/Admin@${ORG}.com/msp" >/dev/null

echo "== enroll peer1..3 (+TLS)"
for N in 1 2 3; do
  P="peer${N}.${ORG}.com"
  fabric-ca-client enroll -u "https://peer${N}:peer${N}pw@${LOCAL_URL#https://}" \
    --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
    --csr.hosts "${P},localhost,${VMIP}" \
    --mspdir "${OUT}/peers/${P}/msp" >/dev/null
  fabric-ca-client enroll -u "https://peer${N}:peer${N}pw@${LOCAL_URL#https://}" \
    --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
    --enrollment.profile tls --csr.hosts "${P},localhost,${VMIP}" \
    --mspdir "${OUT}/peers/${P}/tls" >/dev/null
  mv "${OUT}/peers/${P}/tls/signcerts/cert.pem" "${OUT}/peers/${P}/tls/server.crt"
  mv "${OUT}/peers/${P}/tls/keystore/"*_sk "${OUT}/peers/${P}/tls/server.key"
  rm -rf "${OUT}/peers/${P}/tls/tlscacerts" "${OUT}/peers/${P}/tls/signcerts" "${OUT}/peers/${P}/tls/keystore"
  # TLS cert diterbitkan CA enroll: jangkar TLS = sertifikat CA (CA:TRUE),
  # bukan tls-cert.pem milik server (CA:FALSE).
  cp "${OUT}/peers/${P}/msp/cacerts/"*.pem "${OUT}/peers/${P}/tls/ca.crt"
done

echo "== susun MSP org ${MSPID}"
CACERT_SRC=$(ls "${ADMIN_DST}/cacerts/"*.pem | head -1)
mkdir -p "${OUT}/msp/cacerts" "${OUT}/msp/tlscacerts" "${OUT}/ca" "${OUT}/tlsca"
cp "${CACERT_SRC}" "${OUT}/msp/cacerts/"
cp "${CACERT_SRC}" "${OUT}/msp/tlscacerts/tlsca.${ORG}.com-cert.pem"
cp "${CACERT_SRC}" "${OUT}/ca/${CA_NAME}-cert.pem"
cp "${CACERT_SRC}" "${OUT}/tlsca/tlsca.${ORG}.com-cert.pem"
CACERT_BASE=$(basename "${CACERT_SRC}")
cat > "${OUT}/msp/config.yaml" <<EOF
NodeOUs:
  Enable: true
  ClientOUIdentifier:
    Certificate: cacerts/${CACERT_BASE}
    OrganizationalUnitIdentifier: client
  PeerOUIdentifier:
    Certificate: cacerts/${CACERT_BASE}
    OrganizationalUnitIdentifier: peer
  AdminOUIdentifier:
    Certificate: cacerts/${CACERT_BASE}
    OrganizationalUnitIdentifier: admin
  OrdererOUIdentifier:
    Certificate: cacerts/${CACERT_BASE}
    OrganizationalUnitIdentifier: orderer
EOF
for N in 1 2 3; do
  P="peer${N}.${ORG}.com"
  mkdir -p "${OUT}/peers/${P}/msp/tlscacerts"
  cp "${OUT}/peers/${P}/msp/cacerts/"*.pem "${OUT}/peers/${P}/msp/tlscacerts/tlsca.${ORG}.com-cert.pem"
  cp "${OUT}/msp/config.yaml" "${OUT}/peers/${P}/msp/config.yaml"
done
cp "${OUT}/msp/config.yaml" "${ADMIN_DST}/config.yaml"

echo "OK: ${OUT}"
find "${OUT}" -name server.crt | sort
