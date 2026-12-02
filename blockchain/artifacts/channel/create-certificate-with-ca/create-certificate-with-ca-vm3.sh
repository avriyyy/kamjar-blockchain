#!/usr/bin/env bash
# Enroll sertifikat OrgC (pengawas) + org orderer di vm3.
# Pakai: ./create-certificate-with-ca-vm3.sh <IP_PUBLIK_VM3>
# CAOrgC (7054) dan CAOrderer (8054) harus sudah hidup (P1-11).
set -euo pipefail

VMIP="${1:?pakai: $0 <IP_PUBLIK_VM3>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
command -v fabric-ca-client >/dev/null || { echo "fabric-ca-client tidak ada di PATH"; exit 1; }

enroll_peer_org() {
  local ORG="$1" MSPID="$2" CA_PORT="$3"
  local CA_NAME="ca.${ORG}.com" LOCAL_URL="https://localhost:${CA_PORT}"
  local TLS_CERT="${SCRIPT_DIR}/${CA_NAME}/tls-cert.pem"
  local OUT="${SCRIPT_DIR}/../crypto-config/peerOrganizations/${ORG}.com"
  local ADMIN_DST="${OUT}/users/Admin@${ORG}.com/msp"
  [ -f "${TLS_CERT}" ] || { echo "tidak ada ${TLS_CERT}: CA ${CA_NAME} belum hidup?"; exit 1; }

  echo "== enroll bootstrap admin ${MSPID}"
  fabric-ca-client enroll -u "https://admin:adminpw@${LOCAL_URL#https://}" \
    --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
    --mspdir "${ADMIN_DST}" >/dev/null

  export FABRIC_CA_CLIENT_HOME="${OUT}/users/Admin@${ORG}.com"
  echo "== affiliation ${ORG}"
  fabric-ca-client affiliation add "${ORG}" -u "${LOCAL_URL}" --tls.certfiles "${TLS_CERT}" >/dev/null 2>&1 || \
    echo "(afiliasi ${ORG} sudah ada, lanjut)"

  echo "== register peer, user, admin ${MSPID}"
  for N in 1 2 3; do
    fabric-ca-client register --caname "${CA_NAME}" --id.name "peer${N}" --id.secret "peer${N}pw" -u "${LOCAL_URL}" \
      --id.type peer --id.affiliation "${ORG}" --tls.certfiles "${TLS_CERT}" >/dev/null
  done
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
}

enroll_peer_org orgc OrgC 7054

# ---- Org orderer (CA di 8054) ----
ORG=orgorderer
MSPID=OrdererMSP
CA_NAME=ca.orgorderer.com
CA_PORT=8054
LOCAL_URL="https://localhost:${CA_PORT}"
TLS_CERT="${SCRIPT_DIR}/${CA_NAME}/tls-cert.pem"
OUT="${SCRIPT_DIR}/../crypto-config/ordererOrganizations/${ORG}.com"
ADMIN_DST="${OUT}/users/Admin@${ORG}.com/msp"
[ -f "${TLS_CERT}" ] || { echo "tidak ada ${TLS_CERT}: CA ${CA_NAME} belum hidup?"; exit 1; }

echo "== enroll bootstrap admin ${MSPID}"
fabric-ca-client enroll -u "https://admin:adminpw@${LOCAL_URL#https://}" \
  --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
  --mspdir "${ADMIN_DST}" >/dev/null

export FABRIC_CA_CLIENT_HOME="${OUT}/users/Admin@${ORG}.com"
echo "== affiliation ${ORG}"
fabric-ca-client affiliation add "${ORG}" -u "${LOCAL_URL}" --tls.certfiles "${TLS_CERT}" >/dev/null 2>&1 || \
  echo "(afiliasi ${ORG} sudah ada, lanjut)"

echo "== register orderer + admin ${MSPID}"
for N in 1 2 3; do
  fabric-ca-client register --caname "${CA_NAME}" --id.name "orderer${N}" --id.secret "orderer${N}pw" -u "${LOCAL_URL}" \
    --id.type orderer --id.affiliation "${ORG}" --tls.certfiles "${TLS_CERT}" >/dev/null
done
fabric-ca-client register --caname "${CA_NAME}" --id.name "${ORG}admin" --id.secret "${ORG}adminpw" -u "${LOCAL_URL}" \
  --id.type admin --id.affiliation "${ORG}" --tls.certfiles "${TLS_CERT}" >/dev/null

echo "== enroll ${ORG}admin"
rm -rf "${OUT}/users/Admin@${ORG}.com"
fabric-ca-client enroll -u "https://${ORG}admin:${ORG}adminpw@${LOCAL_URL#https://}" \
  --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
  --mspdir "${OUT}/users/Admin@${ORG}.com/msp" >/dev/null

echo "== enroll orderer1..3 (+TLS)"
for N in 1 2 3; do
  O="orderer${N}.${ORG}.com"
  fabric-ca-client enroll -u "https://orderer${N}:orderer${N}pw@${LOCAL_URL#https://}" \
    --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
    --csr.hosts "${O},localhost,${VMIP}" \
    --mspdir "${OUT}/orderers/${O}/msp" >/dev/null
  fabric-ca-client enroll -u "https://orderer${N}:orderer${N}pw@${LOCAL_URL#https://}" \
    --caname "${CA_NAME}" --tls.certfiles "${TLS_CERT}" \
    --enrollment.profile tls --csr.hosts "${O},localhost,${VMIP}" \
    --mspdir "${OUT}/orderers/${O}/tls" >/dev/null
  mv "${OUT}/orderers/${O}/tls/signcerts/cert.pem" "${OUT}/orderers/${O}/tls/server.crt"
  mv "${OUT}/orderers/${O}/tls/keystore/"*_sk "${OUT}/orderers/${O}/tls/server.key"
  rm -rf "${OUT}/orderers/${O}/tls/tlscacerts" "${OUT}/orderers/${O}/tls/signcerts" "${OUT}/orderers/${O}/tls/keystore"
  cp "${OUT}/orderers/${O}/msp/cacerts/"*.pem "${OUT}/orderers/${O}/tls/ca.crt"
done

echo "== susun MSP ${MSPID}"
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
  O="orderer${N}.${ORG}.com"
  mkdir -p "${OUT}/orderers/${O}/msp/tlscacerts"
  cp "${OUT}/orderers/${O}/msp/cacerts/"*.pem "${OUT}/orderers/${O}/msp/tlscacerts/tlsca.${ORG}.com-cert.pem"
  cp "${OUT}/msp/config.yaml" "${OUT}/orderers/${O}/msp/config.yaml"
done
cp "${OUT}/msp/config.yaml" "${ADMIN_DST}/config.yaml"

echo "OK: ${OUT}"
find "${SCRIPT_DIR}/../crypto-config" -name server.crt | sort
