require('dotenv').config();
const express = require('express');
const os = require('os');
const kelas = require('../data/kelas.json');

const app = express();
require('../lib/auth')(app, { brand: 'Bimbel Cerdas Mandiri', warna: '#6d28d9', slogan: 'Kelas intensif matematika, bahasa Inggris, dan penalaran umum.', loginBg: '', aksi: {} });
app.use(express.static(require('path').join(__dirname, '../public')));
const PORT = process.env.PORT || 4001;
const HOST = process.env.HOST || '0.0.0.0';
const NC = (process.env.NEXTCLOUD_URL || '').replace(/\/$/, '');
const F1 = `${NC}/index.php/apps/files/?dir=/${process.env.FOLDER_1 || 'Materi-Bimbel'}`;
const F2 = `${NC}/index.php/apps/files/?dir=/${process.env.FOLDER_2 || 'Setoran-Latihan'}`;

const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
function halaman(crumb, isi, req) {
  return `<!doctype html><html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
  <title>Bimbel Cerdas Mandiri</title><link rel="stylesheet" href="/style.css"></head><body>
  <div class="top"><div class="logo">Bimbel Cerdas Mandiri<span>Kelas Online</span></div><div class="who">${esc(req?.pengguna?.nama || 'Tamu')} &middot; replika <b>${os.hostname()}</b></div></div>${crumb === 'Beranda' ? `<section class="hero"><div class="hin"><div><h2>Siap UTBK 2027</h2><p>Kelas intensif matematika, bahasa Inggris, dan penalaran umum.</p><div class="chips"><span>Try out tiap Sabtu</span><span>Tutor berpengalaman</span><span>98% lolos PTN</span></div></div><svg viewBox="0 0 150 150"><polygon points="75,25 145,60 75,95 5,60"/><path d="M35 75v30c20 18 60 18 80 0V75l-40 20z"/><rect x="132" y="60" width="6" height="45"/></svg></div></section>` : ''}
  <div class="crumb">${crumb}</div><div class="wrap"><div>${isi}</div><div>
    <div class="blk"><h4>Berkas</h4><a href="${F1}" target="_blank">Materi</a><a href="${F2}" target="_blank">Setor latihan</a></div>
    <div class="blk"><h4>Info</h4>Try out: Sabtu 08.00</div></div></div></body></html>`;
}

app.get('/', (req, res) => {
  const daftar = kelas.map(m => `<a class="course" href="/k/${m.kode}"><span class="k">${m.kode}</span>
    <span><b>${m.nama}</b><small>${m.ket} &middot; ${m.sesi.length} sesi</small></span></a>`).join('');
  res.send(halaman('Beranda', `<h1>Kelas saya</h1>${daftar}`, req));
});

app.get('/k/:kode', (req, res) => {
  const m = kelas.find(x => x.kode === req.params.kode);
  if (!m) return res.status(404).send(halaman('<a href="/">Beranda</a>', '<div class="err">Data tidak ditemukan.</div>', req));
  const sesi = m.sesi.map((s, i) => `<div class="week"><span class="n">Sesi ${i + 1}</span><span class="t">${s}</span><a href="${F1}" target="_blank">Materi</a></div>`).join('');
  res.send(halaman(`<a href="/">Beranda</a> / ${m.nama}`, `<h1>${m.nama}</h1>${sesi}<a class="btn" href="${F2}" target="_blank">Setor latihan</a>`, req));
});

app.get('/health', (req, res) => res.json({ status: 'ok', replika: os.hostname() }));
app.listen(PORT, HOST, () => console.log(`Bimbel Cerdas Mandiri berjalan di http://${HOST}:${PORT}`));
