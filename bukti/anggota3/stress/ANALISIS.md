# Stress test portal: 1 vs 3 vs 5 replika

Alat: oha 1.17 (hey tidak bisa dipasang karena berkas rilisnya sudah tidak tersedia).
Beban dikirim dari laptop host ke `http://192.168.122.100:4001/login` lewat routing mesh Swarm.
Tiap percobaan 30 detik, setelah pemanasan 300 request. Batas tiap replika 0,5 CPU dan 256 MB.
Skrip: `scripts/stress-test.sh`. Hasil mentah per percobaan: `r<replika>-c<koneksi>.txt`.

| Replika | Koneksi | Request/detik | Rata-rata (ms) | p95 (ms) | Error |
|---|---|---|---|---|---|
| 1 | 10 | 2.699,7 | 3,70 | 4,69 | 0% |
| 1 | 50 | 2.651,5 | 18,90 | 72,20 | 0% |
| 1 | 200 | 2.767,2 | 72,20 | 100,70 | 0% |
| 3 | 10 | 5.989,9 | 1,67 | 2,02 | 0% |
| 3 | 50 | 6.446,7 | 7,75 | 57,69 | 0% |
| 3 | 200 | 6.217,5 | 32,10 | 84,50 | 0% |
| 5 | 10 | 13.204,5 | 0,76 | 0,86 | 0% |
| 5 | 50 | 13.709,8 | 3,64 | 5,30 | 0% |
| 5 | 200 | 13.401,2 | 14,88 | 66,59 | 0% |

![Grafik](grafik-stress-test.png)

## Analisis

- Dengan 1 replika, throughput tertahan di sekitar 2.700 request/detik di semua tingkat beban. Replika sudah jenuh
  (batas 0,5 CPU), sehingga beban tambahan hanya memperpanjang antrean: latensi rata-rata naik dari 3,7 ms ke 72,2 ms.
- 3 replika menaikkan throughput sekitar 2,3 kali (sekitar 6.200 request/detik) dan menurunkan latensi rata-rata
  lebih dari separuh. 5 replika menaikkan throughput sekitar 5 kali dibanding 1 replika (sekitar 13.400 request/detik).
- Kenaikan dari 1 ke 3 replika lebih kecil dari 3 kali. Kemungkinan penyebabnya: routing mesh membagi beban per koneksi
  TCP, bukan per request, sehingga koneksi keep-alive dari alat uji tidak selalu terbagi rata; dan satu dari 3 replika
  berada di VM1 yang juga menjalankan Nextcloud, MariaDB, dan registry.
- Tidak ada request yang gagal di 9 percobaan, termasuk pada 200 koneksi dengan 1 replika.
- Kesimpulan: 3 replika (konfigurasi `stack.yml`) cukup untuk beban harian. Menjelang try out, portal bisa dinaikkan ke
  5 replika dengan `docker service scale bimbel_portal=5` tanpa downtime.

## Keterbatasan

- Beban berasal dari satu laptop, sehingga batas atas mungkin juga dipengaruhi kemampuan laptop dan jaringan virtual.
- Endpoint `/login` ringan dan tidak menyentuh Nextcloud; unggahan berkas diuji terpisah (simulasi 50 siswa).
