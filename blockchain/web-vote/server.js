// Aplikasi web e-voting: tiap klik diteruskan ke chaincode evote asli
// (peer CLI + IPFS + openssl di VM1). Tanpa dependency npm.
const http = require('http');
const fs = require('fs');
const path = require('path');
const { exec } = require('child_process');

const PORT = 8090;
const TUGAS = '/home/ubuntu/fab/blockchain/tugas';
const SHELL_ENV = Object.assign({}, process.env, {
  HOME: '/home/ubuntu',
  PATH: '/home/ubuntu/fabric/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
  FABRIC_LOGGING_SPEC: 'ERROR',
});
const PREFIX = `cd ${TUGAS} && . ../scripts/envVar.sh >/dev/null && . ./common.sh && `;
const OK_INPUT = /^[A-Za-z0-9][A-Za-z0-9 _.\-]{0,39}$/;
const OK_CID = /^[A-Za-z0-9]{10,80}$/;

function sh(cmd, timeoutMs) {
  return new Promise((resolve) => {
    exec(PREFIX + cmd, { timeout: timeoutMs || 60000, env: SHELL_ENV, maxBuffer: 4 * 1024 * 1024, shell: '/bin/bash' },
      (err, stdout, stderr) => resolve({ err: err ? String(err.message || err) : null,
        out: (stdout + stderr).trim(), stdout: stdout.trim(), stderr: stderr.trim() }));
  });
}

function valid(s) { return typeof s === 'string' && OK_INPUT.test(s); }
function q(s) { return `'${s}'`; } // aman: OK_INPUT menolak kutip
function lastLine(s) { const t = String(s || '').trim().split('\n').pop(); return t || 'perintah peer tidak mengembalikan output'; }
function stripAnsi(s) { return s.replace(/\x1b\[[0-9;]*m/g, ''); }
function extractJson(s) { // ambil objek JSON pertama-terakhir dari output peer (abaikan baris log)
  const t = stripAnsi(s);
  const a = t.indexOf('{'), b = t.lastIndexOf('}');
  if (a < 0 || b <= a) throw new Error('no JSON');
  return JSON.parse(t.slice(a, b + 1));
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let b = '';
    req.on('data', (c) => { b += c; if (b.length > 4096) req.destroy(); });
    req.on('end', () => { try { resolve(JSON.parse(b || '{}')); } catch (e) { reject(e); } });
    req.on('error', reject);
  });
}

function send(res, code, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(code, { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) });
  res.end(body);
}

async function handleApi(req, res, url) {
  // GET /api/status -> tinggi + hash blok di 3 org
  if (req.method === 'GET' && url.pathname === '/api/status') {
    const r = await sh(`for O in orga orgb orgc; do setGlobals $O 1 >/dev/null; ` +
      `peer channel getinfo -c votechannel 2>/dev/null | grep -o '"height":[0-9]*\\|"currentBlockHash":"[^"]*"' | sed "s/^/$O /"; done`);
    const orgs = {};
    r.out.split('\n').forEach((line) => {
      const m = line.match(/^(org[abc]) "height":(\d+)$/);
      const h = line.match(/^(org[abc]) "currentBlockHash":"([^"]+)"$/);
      if (m) { orgs[m[1]] = orgs[m[1]] || {}; orgs[m[1]].height = Number(m[2]); }
      if (h) { orgs[h[1]] = orgs[h[1]] || {}; orgs[h[1]].hash = h[2]; }
    });
    return send(res, 200, { ok: Object.keys(orgs).length === 3, orgs });
  }
  // GET /api/voter?id=VOTER1 -> resi publik
  if (req.method === 'GET' && url.pathname === '/api/voter') {
    const id = url.searchParams.get('id') || '';
    if (!valid(id)) return send(res, 400, { ok: false, error: 'ID pemilih tidak valid' });
    const r = await sh(`voter_pub ${q(id)}`);
    try { return send(res, 200, { ok: true, receipt: extractJson(r.stdout) }); }
    catch (e) { return send(res, 200, { ok: false, error: lastLine(r.out) }); }
  }
  // GET /api/tally -> hasil hitung
  if (req.method === 'GET' && url.pathname === '/api/tally') {
    const r = await sh(`query_at orga 1 '{"function":"GetResult","Args":[]}'`);
    try { return send(res, 200, { ok: true, result: extractJson(r.stdout) }); }
    catch (e) { return send(res, 200, { ok: false, error: lastLine(r.out) }); }
  }
  // POST /api/register {voterID,name} -> daftarkan pemilih
  if (req.method === 'POST' && url.pathname === '/api/register') {
    const b = await readBody(req).catch(() => null);
    if (!b || !valid(b.voterID) || !valid(b.name || 'x'))
      return send(res, 400, { ok: false, error: 'ID/nama tidak valid (huruf, angka, spasi, titik, strip)' });
    const r = await sh(`invoke3 '{"function":"RegisterVoter","Args":["${b.voterID}","${b.name}"]}' 2>&1`, 240000);
    if (/committed with status \(VALID\)/.test(r.out))
      return send(res, 200, { ok: true, message: `${b.voterID} terdaftar (disahkan 3 org)` });
    if (/already registered/.test(r.out))
      return send(res, 200, { ok: false, error: 'voter already registered' });
    // Output meragukan: komit bisa telat, polling status rantai
    // berkali-kali sebelum menjawab (false-negative dilarang).
    let rec = null;
    for (let i = 0; i < 5; i++) {
      if (i > 0) await new Promise((r) => setTimeout(r, 20000));
      const rc = await sh(`voter_pub ${q(b.voterID)}`);
      try { rec = extractJson(rc.stdout); break; } catch (e) { rec = null; }
    }
    if (rec && rec.voted === false && rec.name === b.name)
      return send(res, 200, { ok: true, message: `${b.voterID} terdaftar (disahkan 3 org)` });
    if (rec)
      return send(res, 200, { ok: false, error: `ID ${b.voterID} sudah terdaftar${rec.voted ? ' dan sudah memilih' : ''}.` });
    return send(res, 200, { ok: false, error: `Pendaftaran ${b.voterID} tidak tercatat di rantai. Coba lagi.` });
  }
  // POST /api/vote {voterID,candidate} -> enkripsi->IPFS->hash->coblos->resi
  if (req.method === 'POST' && url.pathname === '/api/vote') {
    const b = await readBody(req).catch(() => null);
    if (!b || !valid(b.voterID) || !valid(b.candidate))
      return send(res, 400, { ok: false, error: 'ID/kandidat tidak valid' });
    const enc = await sh(`B64=$(printf '%s' ${q(b.candidate)} | openssl pkeyutl -encrypt -pubin ` +
      `-inkey election_public.pem | base64 -w0) && CID=$(printf '%s' "$B64" | sudo -n docker exec -i ipfs ipfs add -q) ` +
      `&& HASH=$(printf '%s' "$B64" | sha256sum | cut -d' ' -f1) && echo "$CID $HASH $B64"`);
    const m = enc.stdout.match(/^([A-Za-z0-9]+) ([0-9a-f]{64}) (\S+)\s*$/);
    if (!m) return send(res, 200, { ok: false, error: 'gagal enkripsi/IPFS: ' + enc.out.split('\n').pop() });
    const [, cid, hash, b64] = m;
    const inv = await sh(`invoke3 '{"function":"CastVote","Args":["${b.voterID}","${cid}","${hash}"]}' ` +
      `'{"choice":"${b64}"}' 2>&1`, 240000);
    const rej = inv.out.match(/already voted|not registered/);
    if (rej) return send(res, 200, { ok: false, error: rej[0] });
    // Tidak ada penolakan tegas: komit bisa telat, polling resi
    // berkali-kali sebelum menjawab (false-negative dilarang).
    let rec = null;
    for (let i = 0; i < 5; i++) {
      if (i > 0) await new Promise((r) => setTimeout(r, 20000));
      const rc = await sh(`voter_pub ${q(b.voterID)}`);
      try {
        const cur = extractJson(rc.stdout);
        if (cur.voted === true && cur.cid === cid && cur.hash === hash)
          return send(res, 200, { ok: true, cid, hash, receipt: cur });
        rec = cur;
        if (cur.voted === true) break; // sudah memilih sebelumnya -> bukan vote ini
      } catch (e) {
        if (/not found/i.test(rc.stdout + ' ' + rc.stderr)) break;
      }
    }
    if (rec && rec.voted === true)
      return send(res, 200, { ok: false, error: 'ID ini sudah memilih. Coblosan baru tidak tercatat.' });
    if (rec)
      return send(res, 200, { ok: false, error: 'ID sudah terdaftar tetapi coblosan tidak tercatat. Coba lagi.' });
    return send(res, 200, { ok: false, error: `ID ${b.voterID} tidak terdaftar dan coblosan tidak tercatat.` });
  }
  // POST /api/audit {voterID} -> cocokkan hash rantai vs IPFS
  if (req.method === 'POST' && url.pathname === '/api/audit') {
    const b = await readBody(req).catch(() => null);
    if (!b || !valid(b.voterID)) return send(res, 400, { ok: false, error: 'ID pemilih tidak valid' });
    const rc = await sh(`voter_pub ${q(b.voterID)}`);
    let receipt = null;
    try { receipt = extractJson(rc.stdout); } catch (e) { return send(res, 200, { ok: false, error: lastLine(rc.out) }); }
    if (!receipt.voted) return send(res, 200, { ok: true, voted: false, message: `${b.voterID} belum memilih` });
    if (!OK_CID.test(receipt.cid || '')) return send(res, 200, { ok: false, error: 'CID di rantai tidak valid' });
    const got = await sh(`sudo -n docker exec ipfs ipfs cat ${q(receipt.cid)} | sha256sum | cut -d' ' -f1`);
    const ipfsHash = got.out.trim().split(/\s+/)[0];
    return send(res, 200, { ok: true, voted: true, chainHash: receipt.hash, ipfsHash, match: ipfsHash === receipt.hash });
  }
  // POST /api/tamper {voterID} -> simulasi ubahan 1 byte (berkas /tmp saja)
  if (req.method === 'POST' && url.pathname === '/api/tamper') {
    const b = await readBody(req).catch(() => null);
    if (!b || !valid(b.voterID)) return send(res, 400, { ok: false, error: 'ID pemilih tidak valid' });
    const rc = await sh(`voter_pub ${q(b.voterID)}`);
    let receipt = null;
    try { receipt = extractJson(rc.stdout); } catch (e) { return send(res, 200, { ok: false, error: lastLine(rc.out) }); }
    if (!receipt.voted) return send(res, 200, { ok: true, voted: false, message: `${b.voterID} belum memilih` });
    const t = await sh(`sudo -n docker exec ipfs ipfs cat ${q(receipt.cid)} > /tmp/web_asli.b64 && ` +
      `cp /tmp/web_asli.b64 /tmp/web_ubah.b64 && printf X >> /tmp/web_ubah.b64 && sha256sum /tmp/web_asli.b64 /tmp/web_ubah.b64`);
    const sums = t.out.match(/^[0-9a-f]{64}/gm) || [];
    return send(res, 200, { ok: true, voted: true, chainHash: receipt.hash, asliHash: sums[0] || '', ubahHash: sums[1] || '' });
  }
  // POST /api/open {privateKey} -> dekripsi semua coblosan + pemenang
  if (req.method === 'POST' && url.pathname === '/api/open') {
    const b = await readBody(req).catch(() => null);
    const key = b && b.privateKey;
    if (typeof key !== 'string' || key.length > 8192 || !/PRIVATE KEY/.test(key))
      return send(res, 400, { ok: false, error: 'Tempel kunci privat pemilu (format PEM).' });
    const t = await sh(`query_at orga 1 '{"function":"GetResult","Args":[]}'`);
    let tally = null;
    try { tally = extractJson(t.stdout); } catch (e) { return send(res, 200, { ok: false, error: lastLine(t.out) }); }
    const receipts = (tally.receipts || []).filter((x) => x && OK_CID.test(x.cid || '') && OK_INPUT.test(x.voterID || ''));
    if (!receipts.length)
      return send(res, 200, { ok: true, turnout: tally.turnout || 0, counts: {}, details: [], winner: null, tie: false });
    const kb64 = Buffer.from(key, 'utf8').toString('base64');
    const per = receipts.map((x) =>
      `P=$(sudo -n docker exec ipfs ipfs cat '${x.cid}' | base64 -d | openssl pkeyutl -decrypt -inkey "$K" 2>/dev/null || true); echo "${x.voterID}:$P"`).join('; ');
    const d = await sh(`K=$(mktemp /tmp/webkey.XXXXXX) && trap "rm -f $K" EXIT && echo '${kb64}' | base64 -d > "$K" && ${per}; rm -f "$K"`, 120000);
    const details = [];
    const counts = {};
    d.stdout.split('\n').forEach((line) => {
      const i = line.indexOf(':');
      if (i < 0) return;
      const v = line.slice(0, i), p = line.slice(i + 1);
      if (!OK_INPUT.test(v) || !OK_INPUT.test(p)) return;
      details.push({ voterID: v, choice: p });
      counts[p] = (counts[p] || 0) + 1;
    });
    if (details.length !== receipts.length)
      return send(res, 200, { ok: false, error: 'Kunci salah atau tidak bisa membuka coblosan.' });
    let winner = null, best = -1, tie = false;
    Object.keys(counts).sort().forEach((k) => {
      if (counts[k] > best) { best = counts[k]; winner = k; tie = false; }
      else if (counts[k] === best) { tie = true; }
    });
    return send(res, 200, { ok: true, turnout: tally.turnout, counted: details.length, counts, details, winner: tie ? null : winner, tie });
  }
  return send(res, 404, { ok: false, error: 'endpoint tidak dikenal' });
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  if (url.pathname === '/api/status' || url.pathname === '/api/voter' || url.pathname === '/api/tally' ||
      url.pathname === '/api/register' || url.pathname === '/api/vote' ||
      url.pathname === '/api/audit' || url.pathname === '/api/tamper' || url.pathname === '/api/open') {
    handleApi(req, res, url).catch((e) => send(res, 500, { ok: false, error: String(e) }));
    return;
  }
  if (url.pathname === '/' || url.pathname === '/index.html') {
    const html = fs.readFileSync(path.join(__dirname, 'index.html'));
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Content-Length': html.length });
    res.end(html);
    return;
  }
  res.writeHead(404, { 'Content-Type': 'text/plain' });
  res.end('tidak ditemukan');
});

server.listen(PORT, '0.0.0.0', () => console.log(`web-vote jalan di port ${PORT}`));
