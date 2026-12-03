'use strict';

// Chaincode e-voting (dijalankan sebagai CCAAS: fabric-chaincode-node server).
// Model data:
// - State publik: election {electionID, title, turnout} dan voter_<ID>
//   {voterID, name, voted, cid, hash}. CID + hash adalah resi publik suara.
// - Koleksi privat votePrivate: voter_<ID> -> pilihan terenkripsi (base64).
//   Pilihan masuk lewat transient field "choice" sehingga tidak pernah
//   tertulis di blockchain maupun dibaca org lain; hanya ciphertext-nya
//   yang disimpan privat + di IPFS.

const { Contract } = require('fabric-contract-api');

const COLLECTION = 'votePrivate';

class EvoteContract extends Contract {
  // InitElection dipanggil sekali oleh penyelenggara (setup-tugas.sh).
  async InitElection(ctx, electionID, title) {
    const exists = await ctx.stub.getState('election');
    if (exists && exists.length > 0) {
      throw new Error('election already initialized');
    }
    const doc = { electionID, title: title || '', turnout: 0 };
    await ctx.stub.putState('election', Buffer.from(JSON.stringify(doc)));
    return JSON.stringify({ ok: true, electionID });
  }

  // RegisterVoter mendaftarkan pemilih sebelum masa coblos.
  async RegisterVoter(ctx, voterID, name) {
    const key = `voter_${voterID}`;
    const cur = await ctx.stub.getState(key);
    if (cur && cur.length > 0) {
      throw new Error(`voter ${voterID} already registered`);
    }
    const rec = { voterID, name: name || '', voted: false, cid: '', hash: '' };
    await ctx.stub.putState(key, Buffer.from(JSON.stringify(rec)));
    return JSON.stringify(rec);
  }

  // CastVote mencatat satu suara. Argumen: voterID, cid, hash.
  // Transient: {"choice": "<pilihan terenkripsi base64>"}.
  async CastVote(ctx, voterID, cid, hash) {
    const transient = ctx.stub.getTransient();
    const choice = transient.get('choice');
    if (!choice || choice.length === 0) {
      throw new Error('missing transient field "choice" (ciphertext)');
    }
    const key = `voter_${voterID}`;
    const raw = await ctx.stub.getState(key);
    if (!raw || raw.length === 0) {
      throw new Error(`voter ${voterID} not registered`);
    }
    const rec = JSON.parse(raw.toString());
    if (rec.voted) {
      throw new Error(`voter ${voterID} already voted`);
    }
    rec.voted = true;
    rec.cid = cid;
    rec.hash = hash;
    await ctx.stub.putState(key, Buffer.from(JSON.stringify(rec)));
    await ctx.stub.putPrivateData(COLLECTION, key, Buffer.from(choice));
    const elRaw = await ctx.stub.getState('election');
    if (!elRaw || elRaw.length === 0) {
      throw new Error('election not initialized');
    }
    const el = JSON.parse(elRaw.toString());
    el.turnout += 1;
    await ctx.stub.putState('election', Buffer.from(JSON.stringify(el)));
    return JSON.stringify({ ok: true, voterID, cid, hash });
  }

  // GetResult menghitung partisipasi + mengembalikan semua resi publik.
  async GetResult(ctx) {
    const elRaw = await ctx.stub.getState('election');
    const el = elRaw && elRaw.length > 0 ? JSON.parse(elRaw.toString()) : { turnout: 0 };
    const receipts = [];
    const it = await ctx.stub.getStateByRange('voter_', 'voter_\uffff');
    try {
      let res = await it.next();
      while (!res.done) {
        const r = JSON.parse(res.value.value.toString('utf8'));
        if (r.voted) {
          receipts.push({ voterID: r.voterID, cid: r.cid, hash: r.hash });
        }
        res = await it.next();
      }
    } finally {
      await it.close();
    }
    return JSON.stringify({ turnout: el.turnout || 0, counted: receipts.length, receipts });
  }

  // GetPrivateVote mengembalikan pilihan terenkripsi milik pemilih.
  // Transient CLI tiba sebagai bytes mentah (hasil decode base64), jadi data
  // privat disimpan sebagai bytes mentah; kembalikan sebagai base64 agar
  // lossless (toString utf8 akan merusak byte non-UTF8!). Hasilnya identik
  // dengan isi IPFS karena base64 bersifat deterministik.
  async GetPrivateVote(ctx, voterID) {
    const data = await ctx.stub.getPrivateData(COLLECTION, `voter_${voterID}`);
    if (!data || data.length === 0) {
      throw new Error(`no private vote for ${voterID}`);
    }
    return data.toString('base64');
  }

  // GetVoter mengembalikan resi publik satu pemilih.
  async GetVoter(ctx, voterID) {
    const raw = await ctx.stub.getState(`voter_${voterID}`);
    if (!raw || raw.length === 0) {
      throw new Error(`voter ${voterID} not found`);
    }
    return raw.toString();
  }
}

module.exports.contracts = [EvoteContract];
