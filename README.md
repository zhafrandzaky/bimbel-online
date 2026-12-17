# Bimbel Cerdas Mandiri (Kelompok 8, Paket D)

Portal kelas bimbel online yang berjalan multi-replika di Docker Swarm, dengan materi dan setoran latihan di Nextcloud.

| Anggota | Peran |
|---|---|
| Muh. Zhafran Dzaky (60200124161) | Anggota 1, Infrastruktur & Jaringan |
| Ninis Annisa Yunus | Anggota 2, Container & Deployment |
| Arjuna Dwi Putra | Anggota 3, Pengujian & Dokumentasi |

Catatan kerja harian ada di `LOGBOOK.md`, bukti tiap anggota di `bukti/anggota1`, `bukti/anggota2`, `bukti/anggota3`.

## Arsitektur

![Arsitektur](docs/arsitektur.png)

| Komponen | Lokasi | Keterangan |
|---|---|---|
| VM1 `60200124161` | 192.168.122.100, Tailscale 100.107.122.71 | manager Swarm, label `role=data` |
| VM2 `worker-60200124161` | 192.168.122.101 | worker Swarm, label `role=app` |
| `bimbel_portal` | kedua node | Node.js, 3 replika, port 4001, data login di NFS bersama |
| `bimbel_nextcloud` | VM1 (`role==data`) | port 8080, folder Materi-Bimbel dan Setoran-Latihan |
| `bimbel_db` | VM1 (`role==data`) | MariaDB 11.4 |
| `bimbel_redis` | VM1 (`role==data`) | penguncian berkas Nextcloud |
| `registry` | VM1 | registry image lokal `127.0.0.1:5000` |
| Jaringan | overlay `bimbel-net` 10.0.1.0/24 | dipakai semua service |
| Rahasia | Docker secret | `bimbel_session_secret`, `bimbel_db_root_password`, `bimbel_db_password`, `bimbel_nc_admin_password` |

## Akses untuk asisten

1. Pasang Tailscale dan login dengan akun apa pun.
2. Buka tautan share Tailscale yang ada di laporan, lalu klik **Accept**. Mesin `60200124161` akan muncul.
3. Buka portal di `http://100.107.122.71:4001` dan Nextcloud di `http://100.107.122.71:8080`.
   Gunakan alamat IP, bukan nama MagicDNS, karena hanya IP yang terdaftar di trusted domains Nextcloud.

Akun uji dan tautan share tidak ditulis di repo ini karena repo bersifat publik; keduanya ada di laporan.
Server berjalan di VM pada laptop Anggota 1, jadi akses hanya tersedia saat laptop dan kedua VM menyala.

## Runbook: menjalankan dari server kosong

Asumsi: dua server Ubuntu 22.04 di jaringan 192.168.122.0/24, user dengan sudo, dan akses internet.
Tanda `[VM1]` berarti dijalankan di manager, `[VM2]` di worker, `[keduanya]` di kedua server.

### 1. Docker dan Swarm

```bash
# [keduanya] pasang Docker
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker $USER   # keluar lalu login ulang

# [VM1] bentuk Swarm
docker swarm init --advertise-addr 192.168.122.100
docker swarm join-token worker  # salin perintah join

# [VM2] gabung sebagai worker (token dari perintah di atas)
docker swarm join --token <TOKEN> 192.168.122.100:2377

# [VM1] label node dan overlay network
docker node update --label-add role=data 60200124161
docker node update --label-add role=app worker-60200124161
docker network create -d overlay --attachable --subnet 10.0.1.0/24 bimbel-net
docker node ls
```

### 2. Firewall

```bash
# [VM1]
sudo ufw default deny incoming
sudo ufw allow from 192.168.122.0/24 to any port 22 proto tcp comment 'SSH dari laptop'
sudo ufw allow 4001/tcp comment 'Portal bimbel'
sudo ufw allow 8080/tcp comment 'Nextcloud bimbel'
sudo ufw allow from 192.168.122.101 to any port 2377 proto tcp comment 'Swarm manajemen'
sudo ufw allow from 192.168.122.101 to any port 7946 comment 'Swarm node discovery'
sudo ufw allow from 192.168.122.101 to any port 4789 proto udp comment 'Swarm overlay VXLAN'
sudo ufw allow from 192.168.122.101 to any port 2049 proto tcp comment 'NFS dari worker'
sudo ufw enable

# [VM2] sama, tetapi port Swarm hanya dari 192.168.122.100 dan tanpa NFS
```

Port yang di-publish Docker melewati aturan ufw biasa. Registry di port 5000 ditutup dari luar lewat chain
`DOCKER-USER`, ditambahkan ke `/etc/ufw/after.rules` supaya tetap ada setelah reboot:

```bash
# [keduanya] (di VM2 cukup baris enp1s0)
sudo tee -a /etc/ufw/after.rules >/dev/null <<'EOF'

# BEGIN bimbel: registry 5000 hanya untuk internal Swarm
*filter
:DOCKER-USER - [0:0]
-I DOCKER-USER -i enp1s0 -p tcp -m conntrack --ctorigdstport 5000 -j DROP
-I DOCKER-USER -i tailscale0 -p tcp -m conntrack --ctorigdstport 5000 -j DROP
COMMIT
# END bimbel
EOF
sudo ufw reload
```

### 3. Penyimpanan bersama untuk portal (NFS)

```bash
# [VM1] server NFS
sudo apt-get install -y nfs-kernel-server
sudo mkdir -p /srv/bimbel/portal-data && sudo chown 1000:1000 /srv/bimbel/portal-data
echo "/srv/bimbel/portal-data 192.168.122.100(rw,sync,no_subtree_check) 192.168.122.101(rw,sync,no_subtree_check)" \
  | sudo tee /etc/exports.d/bimbel.exports
sudo exportfs -ra

# [VM2] klien NFS
sudo apt-get install -y nfs-common
```

### 4. Registry dan image portal

```bash
# [VM1]
docker service create --name registry --constraint node.labels.role==data \
  --publish published=5000,target=5000 \
  --mount type=volume,source=registry-data,target=/var/lib/registry registry:2
git clone https://github.com/zhafrandzaky/bimbel-online.git && cd bimbel-online
docker build -t 127.0.0.1:5000/bimbel-online:1.1 .
docker push 127.0.0.1:5000/bimbel-online:1.1
```

### 5. Docker secret

```bash
# [VM1] nilai acak; salinan disimpan di luar repo dengan izin 600
umask 077; mkdir -p ~/.bimbel-rahasia
for s in bimbel_session_secret bimbel_db_root_password bimbel_db_password bimbel_nc_admin_password; do
  openssl rand -base64 24 | tr -d '\n=+/' > ~/.bimbel-rahasia/$s
  docker secret create $s ~/.bimbel-rahasia/$s
done
```

### 6. Deploy stack

```bash
# [VM1] di folder repo
docker stack deploy -c stack.yml bimbel
docker stack services bimbel   # tunggu portal 3/3, db, nextcloud, redis 1/1
```

Ubah `NEXTCLOUD_URL` dan `NEXTCLOUD_TRUSTED_DOMAINS` di `stack.yml` kalau alamat server berbeda.

### 7. Isi Nextcloud: folder, akun, izin

```bash
# [VM1] aman dijalankan ulang
read -rsp "Password tutor: " PT; echo; read -rsp "Password siswa: " PS; echo
PASS_TUTOR="$PT" PASS_SISWA="$PS" ./scripts/nextcloud-init.sh
PASS_SISWA="$PS" ./scripts/buat-siswa-uji.sh 50      # opsional, akun siswauji01..50 untuk uji beban
PASS_TUTOR="$PT" ./scripts/setoran-per-siswa.sh      # jalankan lagi setiap ada siswa baru
unset PT PS
```

Hasil: grup `tutor` dan `siswa`, akun `tutor` dan `siswa1` sampai `siswa3`, folder Materi-Bimbel (siswa baca saja)
dan Setoran-Latihan (setiap siswa hanya melihat dan mengunggah ke subfoldernya sendiri, tanpa mengubah atau menghapus).

### 8. Cek

```bash
curl -s http://127.0.0.1:4001/health                    # {"status":"ok","replika":"..."}
docker exec -u www-data $(docker ps -qf name=bimbel_nextcloud) php occ status
```

## Menghentikan dan menjalankan kembali

```bash
# [VM1] hentikan aplikasi; volume, secret, dan data NFS tetap ada
docker stack rm bimbel

# [VM1] jalankan kembali
docker stack deploy -c stack.yml bimbel
```

Mematikan server: matikan VM2 lebih dulu, lalu VM1. Saat menyalakan, nyalakan VM1 lebih dulu. Docker dan stack
naik sendiri. Kalau semua replika portal terkumpul di satu node, sebar ulang dengan
`docker service update --force bimbel_portal`.

## Memulihkan dari gangguan

| Gangguan | Yang terjadi | Tindakan |
|---|---|---|
| Container portal mati | Swarm menjalankan pengganti dalam sekitar 11 detik, permintaan dilayani replika lain | tidak perlu tindakan |
| VM2 mati | Swarm memindahkan replika ke VM1 dalam sekitar 28 detik | setelah VM2 hidup: `docker service update --force bimbel_portal` |
| Rilis portal bermasalah | `update_config` dengan `failure_action: rollback` mengembalikan versi lama otomatis | manual: `docker service rollback bimbel_portal` |
| VM1 mati | Nextcloud, database, dan manager ikut mati (lihat risiko 1) | nyalakan VM1, stack naik sendiri |

### Cadangan dan pemulihan data

Perintah berikut disusun dari konfigurasi stack dan belum diuji penuh oleh kelompok.

```bash
# [VM1] cadangan
mkdir -p ~/backup && cd ~/backup
NC=$(docker ps -qf name=bimbel_nextcloud); DB=$(docker ps -qf name=bimbel_db)
docker exec -u www-data $NC php occ maintenance:mode --on
docker exec $DB sh -c 'mariadb-dump -uroot -p"$(cat /run/secrets/bimbel_db_root_password)" --single-transaction nextcloud' > nextcloud-db.sql
sudo tar czf nc-data.tgz -C /var/lib/docker/volumes/bimbel_nc-data/_data .
sudo tar czf portal-data.tgz -C /srv/bimbel/portal-data .
docker exec -u www-data $NC php occ maintenance:mode --off

# [VM1] pemulihan
docker exec -u www-data $NC php occ maintenance:mode --on
docker exec -i $DB sh -c 'mariadb -uroot -p"$(cat /run/secrets/bimbel_db_root_password)" nextcloud' < nextcloud-db.sql
sudo tar xzf nc-data.tgz -C /var/lib/docker/volumes/bimbel_nc-data/_data
sudo tar xzf portal-data.tgz -C /srv/bimbel/portal-data
docker exec -u www-data $NC php occ maintenance:mode --off
docker exec -u www-data $NC php occ files:scan --all
```

## Pengujian

| Skrip | Isi | Hasil | Bukti |
|---|---|---|---|
| `scripts/stress-test.sh` | 1, 3, 5 replika pada 10, 50, 200 koneksi, 30 detik | sekitar 2.700, 6.200, 13.400 request/detik, error 0% | `bukti/anggota3/stress/` |
| `scripts/uji-self-healing.sh` | `docker kill` container dan mematikan worker | pulih 11 s (0 gagal) dan 28 s (2 dari 134 gagal) | `bukti/anggota3/self-healing/` |
| rolling update 1.0 ke 1.1 | curl tiap 0,2 detik | 365 request, 0 gagal | `bukti/anggota3/rolling-update.txt` |
| `scripts/uji-izin-nextcloud.sh` | 12 skenario izin siswa dan tutor | 12 dari 12 lulus | `bukti/anggota3/b09/` |
| `scripts/simulasi-unggah.sh` | 50 siswa unggah bersamaan | 50 dari 50 cocok, rata-rata 7,2 s | `bukti/anggota3/simulasi-50/`, `bukti/anggota3/b09/` |

## Daftar bug

| No | File | Gejala | Penyebab | Perbaikan |
|---|---|---|---|---|
| B-01 | `package.json` | `npm start` gagal: Cannot find module app.js | `main` dan `start` menunjuk `app.js`, file ada di `src/app.js` | ubah ke `src/app.js` |
| B-02 | `src/app.js` | aplikasi berhenti: Cannot find module ./data/kelas.json | path relatif dari folder `src` | `require('../data/kelas.json')` |
| B-03 | `.env` | di container portal tidak bisa diakses dari luar | `HOST=127.0.0.1` hanya loopback | `HOST=0.0.0.0` |
| B-04 | `.env`, `.gitignore` | rahasia sesi ter-commit di repo publik | `.env` tidak diabaikan Git | hapus dari repo, `.env` masuk `.gitignore`, ada `.env.example` |
| B-05 | `lib/auth.js` | rahasia sesi tidak bisa dari Docker secret | hanya membaca variabel `SESSION_SECRET` | dukung `SESSION_SECRET_FILE` |
| B-06 | `lib/auth.js` | `db.json` bisa tertimpa saat beberapa replika menulis | nama file sementara pakai `process.pid`, selalu 1 di container | hostname ditambah angka acak |
| B-07 | `src/app.js` | header selalu menampilkan `peserta_01` | nama ditulis langsung di kode | tampilkan pengguna yang login |
| B-08 | `lib/auth.js` | halaman login memajang akun demo, ada sisa `/kasir.js` | teks demo tidak dibersihkan | hapus kotak demo dan `/kasir.js` |
| B-09 | Nextcloud Setoran-Latihan | siswa bisa melihat setoran siswa lain | izin baca berlaku untuk seluruh folder | subfolder per siswa dengan ACL (`scripts/setoran-per-siswa.sh`) |
| B-10 | `stack.yml` Nextcloud | 3 dari 50 unggahan serentak gagal, lainnya antre sampai 89 s | proses apache2 dimatikan OOM (batas 1 GB), penguncian lewat database | `MaxRequestWorkers 25`, memori 1,5 GB, Redis untuk penguncian |
| B-11 | `stack.yml` portal | tautan Materi dan Setor latihan tidak terbuka bagi asisten | `NEXTCLOUD_URL` menunjuk alamat LAN lokal | ganti ke alamat Tailscale |

B-01 sampai B-08 ditemukan Anggota 2 di kode repo. B-09 sampai B-11 ditemukan dari pengujian Anggota 3 dan
penyiapan akses asisten oleh Anggota 1.

## Analisis risiko

| Risiko | Dampak | Penanganan |
|---|---|---|
| 1. VM1 menjadi titik gagal tunggal: Nextcloud, database, Redis, registry, dan satu-satunya manager ada di VM1 | kalau VM1 mati, materi dan setoran tidak bisa diakses dan cluster tidak bisa dikelola, walau replika portal di VM2 masih hidup | placement constraint mencegah data berpindah ke volume kosong; cadangan berkala (bagian cadangan); di produksi: 3 manager dan penyimpanan bersama untuk database |
| 2. Akses tidak sah: port yang di-publish Docker melewati ufw, dan beberapa akun memakai password sederhana | port internal seperti registry bisa dijangkau dari jaringan; akun lemah bisa ditebak | port 5000 ditutup lewat `DOCKER-USER`; SSH lewat Tailscale hanya dari laptop admin; semua rahasia di Docker secret; di produksi akun portal bawaan dan password uji harus diganti |
| 3. Kehilangan atau kegagalan setoran saat ramai menjelang try out | siswa gagal menyetor atau setoran tertunda | B-10 diperbaiki dan diuji ulang 50 dari 50 cocok; siswa yang gagal menerima error sehingga bisa mengulang; setoran tidak bisa ditimpa atau dihapus siswa |

Batasan lain: server berjalan di VM pada laptop, sehingga akses asisten bergantung pada laptop yang menyala.
Di folder Setoran-Latihan, siswa masih bisa melihat ukuran total folder, tetapi tidak nama atau isi setoran siswa lain.

## Struktur repo

```
Dockerfile, .dockerignore     image portal multi-stage, user non-root, HEALTHCHECK
stack.yml                     portal, Nextcloud, MariaDB, Redis
nextcloud/apache-mpm.conf     batas proses Apache (B-10)
scripts/                      inisialisasi Nextcloud dan skrip pengujian
docs/arsitektur.png           diagram arsitektur (sumber .dot)
bukti/                        bukti per anggota
LOGBOOK.md                    catatan kerja harian
```
