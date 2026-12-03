# E-Voting di Hyperledger Fabric

Perintah setup jaringan private Hyperledger Fabric 3.1.5 untuk e-voting, dengan struktur yang sama seperti file perintah video Pertemuan 14.

IP sudah disesuaikan dengan VM/VPS: VM1 43.173.29.141, VM2 43.134.86.180, VM3 43.173.53.194.

## Pemetaan dari rekam medis ke e-voting

- Channel `medicalchannel` menjadi `votechannel`
- Chaincode `medrec` menjadi `evote`
- OrgA = penyelenggara, OrgB = saksi, OrgC = pengawas
- `CreateRecord` menjadi `CastVote`: pilihan dienkripsi, disimpan di IPFS privat, hash dan CID-nya dicatat di chain
- `GetRecord` menjadi `GetResult`: hitung suara
- `GetPrivateRecord` menjadi `GetPrivateVote`: cek suara sendiri tanpa membuka pilihan orang lain

Nilai yang diganti saat menjalankan: `<TOKEN>` dari `docker swarm join-token -q worker` di vm1, `<ID_IPFS_VM1>` / `<ID_IPFS_VM2>` / `<ID_IPFS_VM3>` dari `docker exec ipfs ipfs id` di tiap VM, `<ID_ORGA>` / `<ID_ORGB>` / `<ID_ORGC>` dari `ccaas/ids.txt` sesudah package chaincode, dan `<BARIS_PUBLIK_VM1>` dari `cat ~/.ssh/id_ed25519.pub` di vm1.

```bash
ip vm1: 43.173.29.141
ip vm2: 43.134.86.180
ip vm3: 43.173.53.194
```

Tiap bagian menyebut VM tempat perintah dijalankan.
IP di atas adalah IP VM/VPS yang dipakai.

---

## Pertemuan 1. Alat dan kontainer hidup

Selesai bila CouchDB, CA, dan IPFS hidup,
serta peer dan orderer masih mati.

---

### 1. Samakan jam. vm1, vm2, dan vm3

```bash
sudo apt-get update && sudo apt-get install -y chrony && ( sudo systemctl stop systemd-timesyncd || true; ) && ( sudo systemctl disable systemd-timesyncd || true; ) && sudo systemctl enable --now chrony && chronyc waitsync 0 0.5 0 2 && timedatectl show -p NTPsynchronized --value
```

### 2. Pasang paket dasar. vm1, vm2, dan vm3

```bash
sudo apt-get install -y acl apt-transport-https ca-certificates curl gnupg software-properties-common git jq tree dos2unix unzip tar gzip build-essential python3 python3-pip python3-cryptography
```

### 3. Pasang Docker. vm1, vm2, dan vm3

```bash
sudo apt-get remove -y docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc && sudo snap remove docker && sudo install -m 0755 -d /etc/apt/keyrings && sudo curl -fsSL --retry 5 --retry-delay 3 -o /etc/apt/keyrings/docker.asc https://download.docker.com/linux/ubuntu/gpg && sudo chmod a+r /etc/apt/keyrings/docker.asc && echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu noble stable" | sudo tee /etc/apt/sources.list.d/docker.list && sudo apt-get update && sudo apt-get install -y docker-ce=5:27.5.1-1~ubuntu.24.04-noble docker-ce-cli=5:27.5.1-1~ubuntu.24.04-noble containerd.io=1.7.25-1 docker-compose-plugin=2.32.4-1~ubuntu.24.04-noble && sudo apt-mark hold docker-ce docker-ce-cli containerd.io docker-compose-plugin && sudo usermod -aG docker "$USER" && sudo systemctl enable --now docker
```

Keluar dari SSH, masuk lagi, lalu:
```bash
docker compose version
```

### 4. Pasang Go 1.23.6. vm1, vm2, dan vm3

```bash
curl -fsSL --retry 5 --retry-delay 3 -o /tmp/go1.23.6.tgz https://go.dev/dl/go1.23.6.linux-amd64.tar.gz && sudo rm -rf /usr/local/go && sudo tar -C /usr/local --no-same-owner -xzf /tmp/go1.23.6.tgz && /usr/local/go/bin/go version
```

### 5. Pasang Node.js 20.20.2. vm1, vm2, dan vm3

```bash
curl -fsSL --retry 5 --retry-delay 3 https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash && export NVM_DIR="$HOME/.nvm" && . "$NVM_DIR/nvm.sh" && nvm install 20.20.2 && nvm alias default 20.20.2 && nvm use 20.20.2 && node -v && npm -v
```

### 6. Unduh binary Fabric. vm1, vm2, dan vm3

```bash
mkdir -p "$HOME/fabric" "$HOME/fab" "$HOME/go" && curl -fsSL --retry 5 --retry-delay 3 -o "$HOME/fabric/install-fabric-3.1.5.sh" "https://raw.githubusercontent.com/hyperledger/fabric/v3.1.5/scripts/install-fabric.sh" && chmod 0755 "$HOME/fabric/install-fabric-3.1.5.sh" && cd "$HOME/fabric" && ./install-fabric-3.1.5.sh --fabric-version 3.1.5 --ca-version 1.5.17 binary && rm -rf "$HOME/fabric/fabric-samples" "$HOME/fabric-samples" && "$HOME/fabric/bin/peer" version && "$HOME/fabric/bin/fabric-ca-client" version && test -s "$HOME/fabric/config/core.yaml" && echo "core.yaml ada"
```

```bash
printf '%s\n' 'export NVM_DIR="$HOME/.nvm"' '[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"' 'export PATH="$HOME/fabric/bin:/usr/local/go/bin:$PATH"' 'export GOROOT=/usr/local/go' 'export GOPATH=$HOME/go' >> "$HOME/.bashrc"
```

### 7. Tarik image Docker. vm1, vm2, dan vm3

```bash
sudo docker pull hyperledger/fabric-ca:1.5.17 && sudo docker pull hyperledger/fabric-peer:3.1.5 && sudo docker pull ipfs/kubo:v0.32.1 && sudo docker pull couchdb:3.4.2 && sudo docker pull hyperledger/fabric-nodeenv:2.5 && sudo docker tag hyperledger/fabric-nodeenv:2.5 hyperledger/fabric-nodeenv:3.1
```

Hanya vm3:
```bash
sudo docker pull hyperledger/fabric-orderer:3.1.5
```

### 8. Salin berkas dan isi IP. vm1, lalu salin hasilnya

```bash
mkdir -p /home/ubuntu/fab && rm -rf /home/ubuntu/fab/blockchain && cp -a /home/ubuntu/blockchain /home/ubuntu/fab/blockchain && find /home/ubuntu/fab/blockchain -type f -name "*.sh" -exec chmod 0755 {} + && find /home/ubuntu/fab/blockchain -type f \( -name "*.yml" -o -name "*.yaml" -o -name "*.sh" -o -name "*.env" \) -print0 | xargs -0 grep -l "GANTI_DENGAN_IP_VM" | xargs -0 -r dos2unix
```

```bash
docker pull node:20.20.2-bookworm-slim && docker run --rm -v /home/ubuntu/fab/blockchain/artifacts/chaincode/evote:/workspace -w /workspace node:20.20.2-bookworm-slim npm install --omit=dev && sudo chown -R ubuntu:ubuntu /home/ubuntu/fab/blockchain/artifacts/chaincode/evote
```

```bash
python3 - <<'PY'
import os
root = "/home/ubuntu/fab/blockchain"
repls = [
    ("GANTI_DENGAN_IP_VM1", "43.173.29.141"),
    ("GANTI_DENGAN_IP_VM2", "43.134.86.180"),
    ("GANTI_DENGAN_IP_VM3", "43.173.53.194"),
]
exts = {".yaml", ".yml", ".json", ".env", ".ejs"}
skip = {"secrets", "tugas", "node_modules"}
for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:] = [d for d in dirnames if d not in skip]
    if set(dirpath.split(os.sep)) & skip:
        continue
    for name in filenames:
        if os.path.splitext(name)[1] not in exts:
            continue
        path = os.path.join(dirpath, name)
        try:
            text = open(path, encoding="utf-8").read()
        except UnicodeDecodeError:
            continue
        new = text
        for old, new_ip in repls:
            new = new.replace(old, new_ip)
        if new != text:
            open(path, "w", encoding="utf-8").write(new)
print("ip terganti")
PY
```

> Catatan: berkas repo ini memakai FQDN (peer1.orga.com, dst.) sehingga tidak ada
> placeholder GANTI_*; langkah replace IP di atas berjalan sebagai no-op terverifikasi.

Salinan ke vm2 dan vm3 ada di bagian 10, sesudah swarm.key dibuat.
Berkas yang disalin harus sudah berisi IP privat.

### 9. Swarm Docker. Compose memakai jaringan eksternal artifacts_test

vm1
```bash
docker swarm init --advertise-addr 43.173.29.141 --default-addr-pool 192.168.224.0/19 --default-addr-pool-mask-length 24 && docker swarm join-token -q worker
```

vm2 dan vm3: TOKEN adalah keluaran perintah join-token di vm1.
```bash
docker swarm join --token <TOKEN> 43.173.29.141:2377
```

vm1
```bash
docker network create --driver overlay --attachable artifacts_test && docker node ls
```

vm1, vm2, dan vm3
```bash
docker run --rm --network artifacts_test --entrypoint /bin/true hyperledger/fabric-ca:1.5.17
```

### 10. Satu swarm.key untuk tiga node. vm1, lalu salin berkas yang sama

```bash
umask 077 && mkdir -p /home/ubuntu/fab/blockchain/artifacts/ipfs && printf '/key/swarm/psk/1.0.0/\n/base16/\n%s\n' "$(openssl rand -hex 32)" > /home/ubuntu/fab/blockchain/artifacts/ipfs/swarm.key && chmod 0644 /home/ubuntu/fab/blockchain/artifacts/ipfs/swarm.key
```

vm1. Buat kunci SSH sekali, lalu tampilkan baris publiknya.
```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N ""
cat ~/.ssh/id_ed25519.pub
```

vm2 dan vm3. TEMPEL BARIS PUBLIK adalah satu baris keluaran cat di vm1.
```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh
echo '<BARIS_PUBLIK_VM1>' >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

vm2 dan vm3. Siapkan folder tujuan.
```bash
mkdir -p /home/ubuntu/fab
```

vm1. Pertanyaan yes/no dijawab yes.
```bash
rsync -a /home/ubuntu/fab/blockchain/ ubuntu@43.134.86.180:/home/ubuntu/fab/blockchain/ && rsync -a /home/ubuntu/fab/blockchain/ ubuntu@43.173.53.194:/home/ubuntu/fab/blockchain/
```

### 11. Nyalakan CouchDB, CA, dan IPFS. Peer dan orderer dimatikan

vm1
```bash
cd /home/ubuntu/fab/blockchain/artifacts/channel/create-certificate-with-ca && docker compose -f docker-compose-vm1.yaml up -d --wait --wait-timeout 180 && cd /home/ubuntu/fab/blockchain/artifacts && docker compose -f docker-compose-vm1.yaml up -d && docker stop peer1.orga.com peer2.orga.com peer3.orga.com
```

vm2
```bash
cd /home/ubuntu/fab/blockchain/artifacts/channel/create-certificate-with-ca && docker compose -f docker-compose-vm2.yaml up -d --wait --wait-timeout 180 && cd /home/ubuntu/fab/blockchain/artifacts && docker compose -f docker-compose-vm2.yaml up -d && docker stop peer1.orgb.com peer2.orgb.com peer3.orgb.com
```

vm3
```bash
cd /home/ubuntu/fab/blockchain/artifacts/channel/create-certificate-with-ca && docker compose -f docker-compose-vm3.yaml up -d --wait --wait-timeout 180 && cd /home/ubuntu/fab/blockchain/artifacts && docker compose -f docker-compose-vm3.yaml up -d && docker stop peer1.orgc.com peer2.orgc.com peer3.orgc.com orderer1.orgorderer.com orderer2.orgorderer.com orderer3.orgorderer.com
```

vm2 dan vm3. Data IPFS di named volume per-VM sehingga otomatis fresh per node;
perintah rm di bawah aman sebagai no-op bila path tidak ada. swarm.key tetap.
```bash
sudo rm -rf /home/ubuntu/fab/blockchain/artifacts/ipfs/data && docker restart ipfs
```

### 12. Sambungkan tiga node IPFS

Di tiap VM, baca identitas node.
docker exec ipfs ipfs id --format='<id>'
<ID_IPFS_VM1>, <ID_IPFS_VM2>, dan <ID_IPFS_VM3> di bawah adalah hasil perintah itu.
vm1
```bash
docker exec ipfs ipfs bootstrap rm --all && docker exec ipfs ipfs config --json Swarm.AddrFilters '[]' && docker exec ipfs ipfs config --json Addresses.NoAnnounce '[]' && docker exec ipfs ipfs config --json Addresses.Announce '["/ip4/43.173.29.141/tcp/4001"]' && docker exec ipfs ipfs bootstrap add /ip4/43.134.86.180/tcp/4001/p2p/<ID_IPFS_VM2> && docker exec ipfs ipfs bootstrap add /ip4/43.173.53.194/tcp/4001/p2p/<ID_IPFS_VM3> && docker exec ipfs ipfs config Addresses.API /ip4/0.0.0.0/tcp/5001 && docker exec ipfs ipfs config Addresses.Gateway /ip4/0.0.0.0/tcp/8080 && docker restart ipfs
```

vm2
```bash
docker exec ipfs ipfs bootstrap rm --all && docker exec ipfs ipfs config --json Swarm.AddrFilters '[]' && docker exec ipfs ipfs config --json Addresses.NoAnnounce '[]' && docker exec ipfs ipfs config --json Addresses.Announce '["/ip4/43.134.86.180/tcp/4001"]' && docker exec ipfs ipfs bootstrap add /ip4/43.173.29.141/tcp/4001/p2p/<ID_IPFS_VM1> && docker exec ipfs ipfs bootstrap add /ip4/43.173.53.194/tcp/4001/p2p/<ID_IPFS_VM3> && docker exec ipfs ipfs config Addresses.API /ip4/0.0.0.0/tcp/5001 && docker exec ipfs ipfs config Addresses.Gateway /ip4/0.0.0.0/tcp/8080 && docker restart ipfs
```

vm3
```bash
docker exec ipfs ipfs bootstrap rm --all && docker exec ipfs ipfs config --json Swarm.AddrFilters '[]' && docker exec ipfs ipfs config --json Addresses.NoAnnounce '[]' && docker exec ipfs ipfs config --json Addresses.Announce '["/ip4/43.173.53.194/tcp/4001"]' && docker exec ipfs ipfs bootstrap add /ip4/43.173.29.141/tcp/4001/p2p/<ID_IPFS_VM1> && docker exec ipfs ipfs bootstrap add /ip4/43.134.86.180/tcp/4001/p2p/<ID_IPFS_VM2> && docker exec ipfs ipfs config Addresses.API /ip4/0.0.0.0/tcp/5001 && docker exec ipfs ipfs config Addresses.Gateway /ip4/0.0.0.0/tcp/8080 && docker restart ipfs
```

vm1, setelah API IPFS menjawab lagi
```bash
docker exec ipfs ipfs swarm connect /ip4/43.134.86.180/tcp/4001/p2p/<ID_IPFS_VM2> && docker exec ipfs ipfs swarm connect /ip4/43.173.53.194/tcp/4001/p2p/<ID_IPFS_VM3> && docker exec ipfs ipfs swarm peers
```

Bukti pertemuan 1: tiap node memuat dua peer.
vm1 dan vm2: 3 CouchDB, 1 CA, 1 IPFS. Peer mati.
vm3: 3 CouchDB, 2 CA, 1 IPFS. Peer dan orderer mati.

---

## Pertemuan 2. Channel, chaincode, dan empat pengujian

---

### 1. Nama host mengarah ke IP privat. vm1, vm2, dan vm3

```bash
sudo tee -a /etc/hosts >/dev/null <<'EOF'
# BEGIN FABRIC HOSTS
43.173.29.141 peer1.orga.com peer2.orga.com peer3.orga.com ca.orga.com
43.134.86.180 peer1.orgb.com peer2.orgb.com peer3.orgb.com ca.orgb.com
43.173.53.194 peer1.orgc.com peer2.orgc.com peer3.orgc.com ca.orgc.com orderer1.orgorderer.com orderer2.orgorderer.com orderer3.orgorderer.com ca.orgorderer.com
# END FABRIC HOSTS
EOF
getent hosts peer1.orga.com orderer1.orgorderer.com ca.orgb.com
```

### 2. Sertifikat. CA sudah hidup dari pertemuan 1

vm1
```bash
sudo chown -R ubuntu:ubuntu /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config && cd /home/ubuntu/fab/blockchain/artifacts/channel/create-certificate-with-ca && export PATH="$HOME/fabric/bin:$PATH" && ./create-certificate-with-ca-vm1.sh 43.173.29.141 && openssl x509 -noout -ext subjectAltName -in /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/peerOrganizations/orga.com/peers/peer1.orga.com/tls/server.crt
```

vm2
```bash
sudo chown -R ubuntu:ubuntu /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config && cd /home/ubuntu/fab/blockchain/artifacts/channel/create-certificate-with-ca && export PATH="$HOME/fabric/bin:$PATH" && ./create-certificate-with-ca-vm2.sh 43.134.86.180 && openssl x509 -noout -ext subjectAltName -in /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/peerOrganizations/orgb.com/peers/peer1.orgb.com/tls/server.crt
```

vm3
```bash
sudo chown -R ubuntu:ubuntu /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config && cd /home/ubuntu/fab/blockchain/artifacts/channel/create-certificate-with-ca && export PATH="$HOME/fabric/bin:$PATH" && ./create-certificate-with-ca-vm3.sh 43.173.53.194 && openssl x509 -noout -ext subjectAltName -in /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/ordererOrganizations/orgorderer.com/orderers/orderer1.orgorderer.com/tls/server.crt
```

vm2 dan vm3. CA menulis berkas sebagai root. Kembalikan pemiliknya ke ubuntu.
```bash
sudo chown -R ubuntu:ubuntu /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config
```

vm1. Tarik sertifikat orgb dari vm2, serta orgc dan orgorderer dari vm3.
```bash
mkdir -p /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/peerOrganizations /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/ordererOrganizations && rsync -a ubuntu@43.134.86.180:/home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/peerOrganizations/orgb.com/ /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/peerOrganizations/orgb.com/ && rsync -a ubuntu@43.173.53.194:/home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/peerOrganizations/orgc.com/ /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/peerOrganizations/orgc.com/ && rsync -a ubuntu@43.173.53.194:/home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/ordererOrganizations/orgorderer.com/ /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/ordererOrganizations/orgorderer.com/
```

### 3 dan 4. Blok channel dan koleksi privat. vm1

configtx.yaml dan collections_config.json sudah terisi. Jangan ditulis ulang.
```bash
cd /home/ubuntu/fab/blockchain/artifacts/channel && dos2unix create-artifacts.sh configtx.yaml && export PATH="$HOME/fabric/bin:$PATH" && ./create-artifacts.sh && ls -l /home/ubuntu/fab/blockchain/artifacts/channel/channel-artifacts/votechannel.block
```

vm1. Salin crypto-config dan channel-artifacts ke vm2 dan vm3.
```bash
rsync -a /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/ ubuntu@43.134.86.180:/home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/ && rsync -a /home/ubuntu/fab/blockchain/artifacts/channel/channel-artifacts/ ubuntu@43.134.86.180:/home/ubuntu/fab/blockchain/artifacts/channel/channel-artifacts/ && rsync -a /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/ ubuntu@43.173.53.194:/home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/ && rsync -a /home/ubuntu/fab/blockchain/artifacts/channel/channel-artifacts/ ubuntu@43.173.53.194:/home/ubuntu/fab/blockchain/artifacts/channel/channel-artifacts/
```

### 5. Nyalakan orderer, lalu join. vm3

```bash
printf 'VM1_IP=43.173.29.141\nVM2_IP=43.134.86.180\nVM3_IP=43.173.53.194\n' > /home/ubuntu/fab/blockchain/scripts/lab-ip.env && docker start orderer1.orgorderer.com orderer2.orgorderer.com orderer3.orgorderer.com && cd /home/ubuntu/fab/blockchain/scripts && export PATH="$HOME/fabric/bin:$PATH" && ./1-join-orgc-orderers.sh
```

vm1. Ambil lab-ip.env dari vm3, lalu salin berkas yang sama ke vm2.
```bash
rsync -a ubuntu@43.173.53.194:/home/ubuntu/fab/blockchain/scripts/lab-ip.env /home/ubuntu/fab/blockchain/scripts/lab-ip.env && rsync -a /home/ubuntu/fab/blockchain/scripts/lab-ip.env ubuntu@43.134.86.180:/home/ubuntu/fab/blockchain/scripts/lab-ip.env
```

### 6. Nyalakan peer, lalu join

vm1
```bash
docker start peer1.orga.com peer2.orga.com peer3.orga.com && cd /home/ubuntu/fab/blockchain/scripts && export PATH="$HOME/fabric/bin:$PATH" && ./2-join-peer-orga-lc.sh
```

vm2
```bash
docker start peer1.orgb.com peer2.orgb.com peer3.orgb.com && cd /home/ubuntu/fab/blockchain/scripts && export PATH="$HOME/fabric/bin:$PATH" && ./3-join-peer-orgb-lc.sh
```

vm3
```bash
docker start peer1.orgc.com peer2.orgc.com peer3.orgc.com && cd /home/ubuntu/fab/blockchain/scripts && export PATH="$HOME/fabric/bin:$PATH" && ./4-join-peer-orgc-lc.sh
```

Bukti, di vm1. Ulangi setGlobals untuk orgb di vm2 dan orgc di vm3.
```bash
cd /home/ubuntu/fab/blockchain/scripts && . ./envVar.sh && setGlobals orga 1 && peer channel getinfo -c votechannel && setGlobals orga 2 && peer channel getinfo -c votechannel && setGlobals orga 3 && peer channel getinfo -c votechannel
```

### 7. Deploy chaincode evote

vm1. ID ORGA, ID ORGB, dan ID ORGC diambil dari ccaas/ids.txt.
```bash
cd /home/ubuntu/fab/blockchain/scripts && export PATH="$HOME/fabric/bin:$PATH" && ./5-deploy-chaincode.sh package && cat ccaas/ids.txt
```

```bash
docker run -d --name evote-orga --network artifacts_test --restart unless-stopped -p 43.173.29.141:9999:9999 -e CHAINCODE_SERVER_ADDRESS=0.0.0.0:9999 -e CHAINCODE_ID=<ID_ORGA> -e CORE_CHAINCODE_ID_NAME=<ID_ORGA> -v /home/ubuntu/fab/blockchain/artifacts/chaincode/evote:/opt/evote:ro -w /opt/evote node:20.20.2-bookworm-slim node_modules/.bin/fabric-chaincode-node server --chaincode-address 0.0.0.0:9999 --chaincode-id <ID_ORGA>
```

vm2
```bash
docker run -d --name evote-orgb --network artifacts_test --restart unless-stopped -p 43.134.86.180:9999:9999 -e CHAINCODE_SERVER_ADDRESS=0.0.0.0:9999 -e CHAINCODE_ID=<ID_ORGB> -e CORE_CHAINCODE_ID_NAME=<ID_ORGB> -v /home/ubuntu/fab/blockchain/artifacts/chaincode/evote:/opt/evote:ro -w /opt/evote node:20.20.2-bookworm-slim node_modules/.bin/fabric-chaincode-node server --chaincode-address 0.0.0.0:9999 --chaincode-id <ID_ORGB>
```

vm3
```bash
docker run -d --name evote-orgc --network artifacts_test --restart unless-stopped -p 43.173.53.194:9999:9999 -e CHAINCODE_SERVER_ADDRESS=0.0.0.0:9999 -e CHAINCODE_ID=<ID_ORGC> -e CORE_CHAINCODE_ID_NAME=<ID_ORGC> -v /home/ubuntu/fab/blockchain/artifacts/chaincode/evote:/opt/evote:ro -w /opt/evote node:20.20.2-bookworm-slim node_modules/.bin/fabric-chaincode-node server --chaincode-address 0.0.0.0:9999 --chaincode-id <ID_ORGC>
```

vm1, setelah log ketiga layanan memuat "Bootstrap process completed"
```bash
cd /home/ubuntu/fab/blockchain/scripts && export PATH="$HOME/fabric/bin:$PATH" && ./5-deploy-chaincode.sh lifecycle && . ./envVar.sh && setGlobals orga 1 && FABRIC_LOGGING_SPEC=error peer lifecycle chaincode querycommitted -C votechannel --name evote
```

### 8. Empat pengujian. Semuanya di vm1. Pengujian 2 selesai sebelum pengujian 3

1-alur-normal.sh: daftar pemilih, coblos, cek resi suara.
2-gossip-sync.sh: suara tersebar ke semua peer.
3-failover.sh: voting tetap jalan walau satu peer mati.
4-auditor-verifikasi.sh: auditor cek keaslian suara tanpa melihat pilihan.

```bash
cd /home/ubuntu/fab/blockchain/tugas && export PATH="$HOME/fabric/bin:$HOME/.nvm/versions/node/v20.20.2/bin:$PATH" && ./setup-tugas.sh && ./1-alur-normal.sh && ./2-gossip-sync.sh && ./3-failover.sh && ./4-auditor-verifikasi.sh
```

### 9. Web UI IPFS di tiga VM, Explorer dan Grafana di vm1

/webui mengarah ke berkas CID publik. Swarm privat tidak bisa mengunduhnya, jadi impor berkas lokal.
Di halaman Web UI, isi alamat API dengan IP publik VM itu, port 5001.
vm1. Halaman: http://43.173.29.141:5001/webui
```bash
docker cp /home/ubuntu/fab/blockchain/artifacts/ipfs/webui.car ipfs:/tmp/webui.car && docker exec ipfs ipfs dag import --pin-roots /tmp/webui.car && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Allow-Origin '["http://43.173.29.141:5001", "http://43.173.29.141:8080", "http://127.0.0.1:5001", "http://localhost:5001", "http://127.0.0.1:8080", "http://localhost:8080"]' && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Allow-Methods '["GET", "POST", "PUT", "DELETE", "OPTIONS", "HEAD"]' && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Allow-Headers '["Authorization", "Content-Type", "Range", "X-Requested-With", "X-Stream-Output", "X-Chunked-Output", "X-Content-Length"]' && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Expose-Headers '["Location", "Ipfs-Hash", "X-Stream-Output", "X-Chunked-Output", "X-Content-Length"]' && docker restart ipfs
```

vm2. Halaman: http://43.134.86.180:5001/webui
```bash
docker cp /home/ubuntu/fab/blockchain/artifacts/ipfs/webui.car ipfs:/tmp/webui.car && docker exec ipfs ipfs dag import --pin-roots /tmp/webui.car && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Allow-Origin '["http://43.134.86.180:5001", "http://43.134.86.180:8080", "http://127.0.0.1:5001", "http://localhost:5001", "http://127.0.0.1:8080", "http://localhost:8080"]' && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Allow-Methods '["GET", "POST", "PUT", "DELETE", "OPTIONS", "HEAD"]' && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Allow-Headers '["Authorization", "Content-Type", "Range", "X-Requested-With", "X-Stream-Output", "X-Chunked-Output", "X-Content-Length"]' && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Expose-Headers '["Location", "Ipfs-Hash", "X-Stream-Output", "X-Chunked-Output", "X-Content-Length"]' && docker restart ipfs
```

vm3. Halaman: http://43.173.53.194:5001/webui
```bash
docker cp /home/ubuntu/fab/blockchain/artifacts/ipfs/webui.car ipfs:/tmp/webui.car && docker exec ipfs ipfs dag import --pin-roots /tmp/webui.car && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Allow-Origin '["http://43.173.53.194:5001", "http://43.173.53.194:8080", "http://127.0.0.1:5001", "http://localhost:5001", "http://127.0.0.1:8080", "http://localhost:8080"]' && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Allow-Methods '["GET", "POST", "PUT", "DELETE", "OPTIONS", "HEAD"]' && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Allow-Headers '["Authorization", "Content-Type", "Range", "X-Requested-With", "X-Stream-Output", "X-Chunked-Output", "X-Content-Length"]' && docker exec ipfs ipfs config --json API.HTTPHeaders.Access-Control-Expose-Headers '["Location", "Ipfs-Hash", "X-Stream-Output", "X-Chunked-Output", "X-Content-Length"]' && docker restart ipfs
```

Explorer di http://43.173.29.141:8080/ dan Grafana di http://43.173.29.141:3000/.
```bash
KEY_SK=$(basename /home/ubuntu/fab/blockchain/artifacts/channel/crypto-config/peerOrganizations/orga.com/users/Admin@orga.com/msp/keystore/*_sk) && sed -i "s/EXP_ADMIN_KEY_SK/${KEY_SK}/" /home/ubuntu/fab/blockchain/artifacts/explorer/connection-profile/votechannel.json && cd /home/ubuntu/fab/blockchain/artifacts/explorer && docker compose -p explorer -f docker-compose.yaml up -d --wait --wait-timeout 180 && docker cp patches/FabricGateway.js explorer.mynetwork.com:/opt/explorer/app/platform/fabric/gateway/FabricGateway.js && docker restart explorer.mynetwork.com
```

Prometheus di http://43.173.29.141:9090/ dan Grafana di http://43.173.29.141:3000/.
Masuk Grafana dengan admin / admin.
```bash
cd /home/ubuntu/fab/blockchain/artifacts && docker compose -f docker-compose-monitoring.yaml up -d --wait --wait-timeout 180
```

### 10. Screenshot dari laptop

IP dan port di alamat browser mengikuti VM siswa.
IP yang dibuka adalah IP publik VM. Port yang dibuka adalah port host di docker ps, angka di kiri tanda panah.
Contoh: 0.0.0.0:5001->5001/tcp berarti port host-nya 5001.
IP VM/VPS: vm1 43.173.29.141, vm2 43.134.86.180, vm3 43.173.53.194
Port host: Web UI 5001, Explorer 8080, Grafana 3000, Prometheus 9090.
Security group harus mengizinkan TCP pada port host yang dipilih siswa.
Di Web UI, isi alamat API dengan http://IP_PUBLIK_VM:PORT_HOST_WEB_UI lalu Submit.
vm1
http://IP_PUBLIK_VM1:PORT_HOST_WEB_UI/webui
http://IP_PUBLIK_VM1:PORT_HOST_EXPLORER/
http://IP_PUBLIK_VM1:PORT_HOST_GRAFANA/
http://IP_PUBLIK_VM1:PORT_HOST_PROMETHEUS/
Grafana: admin / admin

vm2
http://IP_PUBLIK_VM2:PORT_HOST_WEB_UI/webui

vm3
http://IP_PUBLIK_VM3:PORT_HOST_WEB_UI/webui

Explorer, Grafana, dan Prometheus hanya ada di vm1.
Web UI IPFS ada di vm1, vm2, dan vm3. Tiap halaman Peers menampilkan dua peer.
Kumpulkan enam screenshot: Web UI tiga VM, Explorer, Grafana, dan Prometheus.
