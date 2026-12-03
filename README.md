# Panduan Mencoba Sistem E-Voting Blockchain

> Teks tugas: "Buat sebuah sistem aplikasi yang diamankan menggunakan
> blockchain, metode blockchain bebas, aplikasi yang dibuat bebas temanya.
> Buat laporan minimal 35 halaman beserta link video presentasi sistem yang
> dibuat dan presentasi penggunaan sistem yang dibuat termasuk proses
> validasi dan deteksi perubahan data di dalam blockchainnya."

File ini berisi catatan langkah bertahap untuk mencoba sistem yang sudah
berjalan: Demo 1-2 = melihat sistem dan menggunakannya, Demo 3-4 = validasi
dan deteksi perubahan data. Catatan ini bisa dipakai juga bila nanti
membuat video.

Sistem: Hyperledger Fabric 3.1.5 privat (3 org: penyelenggara/saksi/pengawas),
channel `votechannel`, chaincode `evote`, IPFS privat 3 node, RSA-2048 per pemilu.

- VM1 = `43.173.29.141` (penyelenggara)
- VM2 = `43.134.86.180` (saksi)
- VM3 = `43.173.53.194` (pengawas + orderer)

## 0. Persiapan

a. Buka 1 terminal SSH ke VM1 (atau pakai pane VPS yang sudah login).

b. Masuk folder kerja dan muat helper (cukup sekali; JALANKAN Demo 1-4
BERURUTAN DALAM SATU sesi shell VM1 yang sama agar helper dan variabel
tetap termuat):

```bash
cd /home/ubuntu/fab/blockchain/tugas && . ../scripts/envVar.sh && . ./common.sh
```

c. Antarmuka web (buka di browser, siapkan 4 tab):

- IPFS VM1/VM2/VM3: http://43.173.29.141:5001/webui#/status (dst.)
- Explorer: http://43.173.29.141:8080/ (masuk: `exploreradmin` /
  `exploreradminpw`)
- Grafana: http://43.173.29.141:3000/ (masuk: `admin` / `admin`) ->
  dasbor Fabric Lab
- Prometheus: http://43.173.29.141:9090/graph (query: `up`)

## Demo 1 - Melihat Sistem Berjalan

Tujuan: membuktikan seluruh lapisan hidup: container, channel, dan ledger.

1a. Daftar container (di VM1):

```bash
sudo docker ps --format "{{.Names}} {{.Status}}" | sort
```

> Terlihat: 3 peer orga, 3 couchdb, ipfs, ca, evote-orga,
> explorer, explorer-db, prometheus, grafana. Semua Up.

1b. Tinggi dan hash blok di 3 organisasi (di VM1):

```bash
for O in orga orgb orgc; do setGlobals $O 1 >/dev/null && echo -n "$O: " \
  && peer channel getinfo -c votechannel 2>/dev/null | grep -o '"height":[0-9]*'; done
```

> Semua height sama (bertambah seiring tiap transaksi di bawah).

1c. Buka Explorer: dasbor menampilkan jumlah blok, transaksi, 9 node,
1 chaincode; tab BLOCKS menampilkan rantai blok votechannel yang
hash-nya bertaut; tab TRANSACTIONS menampilkan transaksi evote.

## Demo 2 - Penggunaan: Mencoblos Langsung

Tujuan: memakai sistem seperti pemilih asli. VOTER5 (Rina) masih abstain,
jadi suaranya bisa dicobloskan langsung sebagai percobaan.

2a. Daftarkan pemilih sudah dilakukan saat setup; cek status VOTER5:

```bash
voter_pub VOTER5
```

> `{"voterID":"VOTER5",...,"voted":false}` (belum memilih, abstain)

2b. Enkripsi pilihan memakai kunci PUBLIK pemilu, simpan ke IPFS, hitung hash:

```bash
B64=$(printf '%s' 'kandidat-b' | openssl pkeyutl -encrypt -pubin \
  -inkey election_public.pem | base64 -w0)
CID=$(printf '%s' "$B64" | docker exec -i ipfs ipfs add -q)
HASH=$(printf '%s' "$B64" | sha256sum | cut -d' ' -f1)
echo "CID=$CID HASH=$HASH"
```

> CID baru (Qm...) dan hash 64 hex tercetak. Tunjukkan: yang akan
> masuk rantai HANYA resi ini, bukan pilihan asli.

2c. Coblos (di-endorse 3 org sesuai policy AND):

```bash
invoke3 "{\"function\":\"CastVote\",\"Args\":[\"VOTER5\", \"${CID}\", \"${HASH}\"]}" \
  "{\"choice\":\"${B64}\"}"
```

> "committed with status (VALID)" di peer1 orga/orgb/orgc.

2d. Cek resi + hitung suara:

```bash
voter_pub VOTER5
query_at orga 1 '{"function":"GetResult","Args":[]}'
```

> Resi VOTER5 voted:true; turnout bertambah 1 (4 -> 5).

## Demo 3 - Validasi: Sistem Menolak yang Tidak Sah

Tujuan: membuktikan aturan main ditegakkan (bukan sekadar tercatat).

3a. Coblos ganda DITOLAK (VOTER1 sudah memilih di sesi uji):

```bash
invoke3 '{"function":"CastVote","Args":["VOTER1","x","y"]}' '{"choice":"eA=="}'
```

> Error: ... "voter VOTER1 already voted"

3b. Pemilih tak terdaftar DITOLAK:

```bash
invoke3 '{"function":"CastVote","Args":["VOTERX","x","y"]}' '{"choice":"eA=="}'
```

> Error: ... "voter VOTERX not registered"

3c. Jelaskan: tiap invoke wajib di-endorse peer OrgA+OrgB+OrgC (policy AND);
tanpa 3 tanda tangan, transaksi tidak akan pernah masuk blok.

## Demo 4 - Deteksi Perubahan Data

Tujuan: membuktikan pemalsuan data pasti ketahuan lewat 3 lapis pemeriksaan.

4a. Lapis 1 - hash blok identik di 3 organisasi (ledger tidak bercabang):

```bash
for O in orga orgb orgc; do setGlobals $O 1 >/dev/null && echo -n "$O: " \
  && peer channel getinfo -c votechannel 2>/dev/null \
  | grep -o '"currentBlockHash":"[^"]*"'; done
```

> Ketiganya menampilkan hash SAMA PERSIS (contoh: dJk1Xsxs...).
> Bila satu peer diubah isinya, hash-nya langsung beda sendiri.

4b. Lapis 2 - audit resi vs IPFS (tanpa dekripsi), untuk VOTER1:

```bash
R=$(voter_pub VOTER1); CID=$(echo "$R" | jq -r .cid); HASH=$(echo "$R" | jq -r .hash)
docker exec ipfs ipfs cat "$CID" | sha256sum
```

> Hash tercetak SAMA dengan $HASH dari chain. Ulangi untuk VOTER2-4
> (atau jalankan ./4-auditor-verifikasi.sh untuk 4/4 sekaligus).

4c. Lapis 3 - SIMULASI UBAHAN: ubah 1 byte salinan data, lihat hash-nya beda
(hanya memakai berkas /tmp, data asli tidak disentuh):

```bash
docker exec ipfs ipfs cat "$CID" > /tmp/asli.b64
cp /tmp/asli.b64 /tmp/ubah.b64 && printf X >> /tmp/ubah.b64
sha256sum /tmp/asli.b64 /tmp/ubah.b64; echo "hash rantai: $HASH"
```

> Hash salinan asli cocok dengan rantai; hash salinan ubahan
> BERBEDA TOTAL. Inilah cara sistem mendeteksi perubahan data.

4d. Bonus - kunci salah tidak bisa membuka suara (VOTER1):

```bash
openssl genrsa -out /tmp/salah.pem 2048 2>/dev/null
query_at orga 1 '{"function":"GetPrivateVote","Args":["VOTER1"]}' \
  2>/dev/null > /tmp/v.bin
base64 -d /tmp/v.bin | openssl pkeyutl -decrypt -inkey /tmp/salah.pem | head -c 60
```

> Keluar sampah biner tak terbaca (bandingkan: kunci asli
> mengembalikan "kandidat-a"). Tanpa kunci pemilu, isi suara aman.

## Demo 5 - Pemantauan

- Grafana (dasbor Fabric Lab): Target UP 9 + grafik CPU/memori 9 peer.
- Prometheus (query "up"): 9 deret bernilai 1; halaman Status > Targets:
  fabric-peers (9/9 up).
- Explorer: angka blok/transaksi bertambah seiring demo 2-4 di atas.

## Saran Urutan Mencoba

1. Buka: masalah pemilu digital + arsitektur 3 org di 3 VPS.
2. Demo 1-2: sistem hidup, coblos VOTER5 live, resi + tally.
3. Demo 3-4: tolak coblos ganda, hash identik, audit cocok, simulasi ubahan.
4. Demo 5: Grafana/Explorer sebagai bukti berjalan + kesimpulan.

CATATAN: perintah di atas dijalankan di VM1 kecuali dinyatakan lain.
Identitas yang terpakai: admin tiap org via skrip envVar (setGlobals).
Jangan matikan container saat demo; bila SSH pane macet, sambung ulang dengan:

```bash
ssh -o ServerAliveInterval=15 -o ServerAliveCountMax=4 ubuntu@<IP-VM>
```
