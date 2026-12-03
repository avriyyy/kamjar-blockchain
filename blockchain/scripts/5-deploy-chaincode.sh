#!/usr/bin/env bash
# Deploy chaincode evote (CCAAS) dari vm1. Dua tahap (lihat E-Voting.md P2-7):
#   ./5-deploy-chaincode.sh package    # bangun paket CCAAS per org + install + tulis ccaas/ids.txt
#   ./5-deploy-chaincode.sh lifecycle  # approve 3 org + commit + cek querycommitted
# Setelah package: jalankan kontainer evote-orga/orgb/orgc (perintah docker run
# di E-Voting.md) dan tunggu "Bootstrap process completed" sebelum lifecycle.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC1091
. ./envVar.sh

MODE="${1:?pakai: $0 package|lifecycle}"
CHANNEL=votechannel
CC_NAME=evote
CC_VERSION=1.0
CC_LABEL="${CC_NAME}_${CC_VERSION}"
SEQ=1
SIG_POLICY="AND('OrgA.member','OrgB.member','OrgC.member')"
COLLECTIONS=../artifacts/channel/collections_config.json

pkg_id_of() { # $1 = nama org kecil (orga/orgb/orgc)
  grep "^ID_${1^^}=" ccaas/ids.txt | cut -d= -f2
}

do_package() {
  mkdir -p ccaas
  rm -f ccaas/ids.txt
  for ORG in orga orgb orgc; do
    echo "== package ${ORG}"
    mkdir -p "ccaas/${ORG}"
    printf '{"address":"evote-%s:9999","dial_timeout":"10s","tls_required":false}' \
      "${ORG}" > "ccaas/${ORG}/connection.json"
    printf '{"type":"ccaas","label":"%s"}' "${CC_LABEL}" > "ccaas/${ORG}/metadata.json"
    ( cd "ccaas/${ORG}" && tar cfz code.tar.gz connection.json \
      && tar cfz "../evote-${ORG}.tar.gz" metadata.json code.tar.gz )
    for N in 1 2 3; do
      setGlobals "${ORG}" "${N}" >/dev/null
      echo "== install ${ORG} di peer${N}.${ORG}.com"
      peer lifecycle chaincode install "ccaas/evote-${ORG}.tar.gz" >&2
    done
    setGlobals "${ORG}" 1 >/dev/null
    local ID
    ID=$(peer lifecycle chaincode queryinstalled 2>/dev/null \
      | sed -n 's/.*Package ID: \([^,]*\), Label.*/\1/p' | head -1)
    [ -n "${ID}" ] || { echo "gagal baca package ID ${ORG}"; exit 1; }
    echo "ID_${ORG^^}=${ID}" >> ccaas/ids.txt
  done
  echo "== ccaas/ids.txt:"; cat ccaas/ids.txt
}

do_lifecycle() {
  [ -f ccaas/ids.txt ] || { echo "belum ada ccaas/ids.txt: jalankan package dulu"; exit 1; }
  for ORG in orga orgb orgc; do
    setGlobals "${ORG}" 1 >/dev/null
    echo "== approve ${ORG}"
    peer lifecycle chaincode approveformyorg \
      --channelID "${CHANNEL}" --name "${CC_NAME}" --version "${CC_VERSION}" \
      --package-id "$(pkg_id_of "${ORG}")" --sequence "${SEQ}" \
      --signature-policy "${SIG_POLICY}" \
      --collections-config "${COLLECTIONS}" \
      --orderer "${ORDERER_ADDR}" --tls --cafile "${ORDERER_CA}"
  done
  echo "== tunggu commit-readiness"
  setGlobals orga 1 >/dev/null
  for _ in $(seq 1 12); do
    READY=$(peer lifecycle chaincode checkcommitreadiness \
      --channelID "${CHANNEL}" --name "${CC_NAME}" --version "${CC_VERSION}" \
      --sequence "${SEQ}" --signature-policy "${SIG_POLICY}" \
      --collections-config "${COLLECTIONS}" \
      --orderer "${ORDERER_ADDR}" --tls --cafile "${ORDERER_CA}" 2>/dev/null || true)
    echo "${READY}"
    if echo "${READY}" | grep -q '"OrgA": true' \
      && echo "${READY}" | grep -q '"OrgB": true' \
      && echo "${READY}" | grep -q '"OrgC": true'; then
      break
    fi
    sleep 5
  done
  echo "== commit"
  peer lifecycle chaincode commit \
    --channelID "${CHANNEL}" --name "${CC_NAME}" --version "${CC_VERSION}" \
    --sequence "${SEQ}" --signature-policy "${SIG_POLICY}" \
    --collections-config "${COLLECTIONS}" \
    --orderer "${ORDERER_ADDR}" --tls --cafile "${ORDERER_CA}" \
    --peerAddresses peer1.orga.com:7051 --tlsRootCertFiles "${CRYPTO}/peerOrganizations/orga.com/peers/peer1.orga.com/tls/ca.crt" \
    --peerAddresses peer1.orgb.com:7051 --tlsRootCertFiles "${CRYPTO}/peerOrganizations/orgb.com/peers/peer1.orgb.com/tls/ca.crt" \
    --peerAddresses peer1.orgc.com:7051 --tlsRootCertFiles "${CRYPTO}/peerOrganizations/orgc.com/peers/peer1.orgc.com/tls/ca.crt"
  echo "== querycommitted"
  peer lifecycle chaincode querycommitted --channelID "${CHANNEL}" --name "${CC_NAME}"
}

case "${MODE}" in
  package) do_package ;;
  lifecycle) do_lifecycle ;;
  *) echo "pakai: $0 package|lifecycle"; exit 1 ;;
esac
