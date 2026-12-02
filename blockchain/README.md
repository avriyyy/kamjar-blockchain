# blockchain/ — E-Voting di Hyperledger Fabric 3.1.5

Jaringan private 3 org × 3 peer + 3 orderer (Raft) untuk e-voting.
Prosedur deploy lengkap ada di `../E-Voting.md`; folder ini berisi semua
berkas yang disalin ke VM1 lalu di-rsync ke VM2/VM3 (langkah P1-8).

## Susunan

- `artifacts/docker-compose-vm{1,2,3}.yaml` — CouchDB ×3, IPFS, peer ×3
  per VM, plus orderer ×3 di vm3. Jaringan overlay `artifacts_test`.
- `artifacts/channel/create-certificate-with-ca/` — compose + script enroll
  CA per VM (`create-certificate-with-ca-vm{1,2,3}.sh`), dijalankan P2-2.
- `artifacts/channel/` — `configtx.yaml` (profil `VoteChannel`),
  `collections_config.json` (koleksi privat `votePrivate`),
  `create-artifacts.sh` (P2-3/4). `crypto-config/` + `channel-artifacts/`
  dibuat saat deploy (di-ignore git).
- `artifacts/chaincode/evote/` — chaincode Node.js (CCAAS):
  `InitElection`, `RegisterVoter`, `CastVote`, `GetResult`,
  `GetPrivateVote`, `GetVoter`.
- `artifacts/ipfs/webui.car` — WebUI kubo 0.32 (diimpor ke swarm privat P2-9).
  `swarm.key` dibuat saat deploy, tidak di-commit.
- `artifacts/explorer/` — compose Explorer 1.1.8 + `config.json`,
  `connection-profile/votechannel.json`, `patches/FabricGateway.js`
  (asLocalhost mati + fallback `_lifecycle` untuk Fabric 3.x).
- `artifacts/monitoring/` — compose + `prometheus.yml` + provisioning Grafana.
- `scripts/` — `envVar.sh` (di-source!), `1-join-orgc-orderers.sh`,
  `2/3/4-join-peer-*.sh`, `5-deploy-chaincode.sh package|lifecycle`.
- `tugas/` — `setup-tugas.sh` + `1-alur-normal.sh`, `2-gossip-sync.sh`,
  `3-failover.sh`, `4-auditor-verifikasi.sh` (+ `common.sh`).

## Catatan desain

- Semua endpoint memakai FQDN (`peer1.orga.com`, dst.) yang dipetakan di
  `/etc/hosts` tiap VM (P2-1); tidak ada placeholder IP di berkas repo.
- `ccaas/ids.txt` berisi package ID utuh (`evote_1.0:<hash>`) — dipakai
  langsung sebagai `CHAINCODE_ID` kontainer CCAAS.
- Anchor peer tidak di-update (tiap peer menarik blok dari orderer +
  gossip intra-org; cukup untuk alur lab, lihat komentar di skrip join).
- Pilihan pemilih dienkripsi RSA-2048 (kunci pemilu dibuat `setup-tugas.sh`);
  ciphertext (base64) masuk IPFS + koleksi privat via transient field,
  sedangkan chain publik hanya menyimpan resi `{cid, hash}`.
- Versi pin: Fabric 3.1.5, CA 1.5.17, kubo 0.32.1, CouchDB 3.4.2,
  Node chaincode 20, Explorer 1.1.8, Prometheus 2.53, Grafana 11.1.
