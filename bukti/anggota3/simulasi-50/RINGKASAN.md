# Simulasi 50 siswa mengunggah setoran bersamaan

Dikerjakan bersama Anggota 2 (Ninis: 50 akun uji dan perbaikan B-10) dan Anggota 3 (Arjuna: simulasi dan pencocokan).
Skrip: `scripts/buat-siswa-uji.sh` (akun siswauji01..50), `scripts/simulasi-unggah.sh` (dijalankan dari laptop).
Tiap siswa mengunggah 1 berkas 200 KB ke Setoran-Latihan lewat WebDAV, ke-50 unggahan dimulai bersamaan.
Jumlah berkas dicocokkan dari akun tutor dengan PROPFIND ke folder Setoran-Latihan.

| | Sebelum perbaikan | Sesudah perbaikan |
|---|---|---|
| Unggahan sukses (HTTP 201) | 47 dari 50 | 50 dari 50 |
| Berkas tercatat di server | 47 | 50 (cocok) |
| Waktu per unggahan rata-rata | 45,5 s | 8,2 s |
| p95 / maksimum | 89,2 s / 89,2 s | 11,4 s / 11,4 s |
| Durasi total | 89,3 s | 11,5 s |
| Proses Apache kena OOM | 3 | 0 |

## Temuan B-10

- Gejala: 3 unggahan putus tanpa jawaban (kode 000) dan unggahan lain antre sampai 89 detik.
- Penyebab: Apache di image nextcloud:apache mengizinkan sampai 150 proses, sedangkan batas memori container 1 GB.
  Saat 50 unggahan datang bersamaan, kernel mematikan proses apache2 karena melewati batas memori (dmesg: Memory
  cgroup out of memory). Penguncian berkas juga masih lewat database karena memcache.locking belum diatur.
- Perbaikan (Anggota 2): `MaxRequestWorkers 25` lewat Docker config `nextcloud/apache-mpm.conf`, batas memori
  1,5 GB, service Redis untuk penguncian berkas dan APCu untuk cache lokal (`scripts/nextcloud-init.sh` bagian 1b).
- Tidak ada setoran yang hilang diam-diam: siswa yang gagal menerima error, sehingga bisa mengunggah ulang.

Bukti mentah: folder `sebelum/` dan `sesudah/`, serta `perbaikan-b10.txt`.
