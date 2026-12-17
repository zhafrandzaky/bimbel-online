# Uji self-healing portal (3 replika)

Skrip: `scripts/uji-self-healing.sh`. Pemantauan dari laptop: curl ke `/health` tiap 0,5 detik, timeout 2 detik.

| Skenario | Cara | Terdeteksi | Pulih 3 replika sehat | Request dari laptop | Gagal |
|---|---|---|---|---|---|
| Container mati | `docker kill` satu container portal di VM1 | 0,6 detik | 11,0 detik | 110 | 0 |
| Node mati | `virsh destroy` VM worker (mati paksa) | 17 detik | 28 detik sejak mati (10,7 detik sejak terdeteksi) | 134 | 2 (1,5%) |

## Analisis

- Container mati: Swarm langsung tahu karena prosesnya berhenti, jadi replika dikeluarkan dari routing mesh
  seketika. Dua replika lain tetap melayani, sehingga tidak ada request yang gagal. Waktu pulih 11 detik terdiri
  dari jeda `restart_policy` 5 detik ditambah waktu start dan HEALTHCHECK pertama.
- Node mati: manager baru menganggap node mati setelah heartbeat tidak diterima selama sekitar 17 detik. Selama
  jeda itu routing mesh masih mengirim sebagian request ke replika di node yang mati, sehingga 2 request gagal
  (pukul 00:45:18 dan 00:45:20). Setelah terdeteksi, 2 replika pengganti berjalan di VM1 dalam 10,7 detik.
- Saat node mati, `docker service ls` sempat menampilkan 5/3 karena task di node mati masih tercatat dengan status
  lama; karena itu skrip menghitung replika sehat hanya di node yang masih hidup.
- Setelah worker hidup kembali, Swarm tidak memindahkan replika secara otomatis; penyebaran ulang dilakukan dengan
  `docker service update --force bimbel_portal`.
- Pengalaman pengguna bisa diperbaiki dengan retry di sisi klien atau reverse proxy, atau dengan memperpendek
  `--dispatcher-heartbeat` Swarm (dengan konsekuensi lalu lintas kontrol yang lebih banyak).
