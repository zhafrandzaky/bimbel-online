#!/usr/bin/env bash
# Simulasi N siswa mengunggah setoran bersamaan ke Setoran-Latihan, lalu cocokkan jumlah berkas di server.
# Jalankan dari perangkat di luar cluster.
# Pakai: PASS_SISWA='...' PASS_TUTOR='...' ./simulasi-unggah.sh [jumlah, bawaan 50] [ukuran KB, bawaan 200]
set -uo pipefail
N=${1:-50}; KB=${2:-200}
NC=${NC:-http://192.168.122.100:8080}
: "${PASS_SISWA:?isi PASS_SISWA}"; : "${PASS_TUTOR:?isi PASS_TUTOR}"
TS=$(date +%Y%m%d-%H%M%S)
OUT=${OUT:-hasil-simulasi-$TS}; mkdir -p "$OUT"
F="$OUT/berkas-setoran.bin"; head -c $((KB*1024)) /dev/urandom > "$F"
dav(){ echo "$NC/remote.php/dav/files/$1/Setoran-Latihan/$2"; }

echo "== pemanasan: login pertama tiap akun"
for i in $(seq -w 1 "$N"); do
  curl -s -o /dev/null -u "siswauji$i:$PASS_SISWA" -X PROPFIND -H "Depth: 0" "$(dav "siswauji$i" '')"
done

echo "== simulasi: $N siswa mengunggah berkas $KB KB bersamaan"
mulai=$(date +%s.%N); echo "mulai  : $(date +%T)"
for i in $(seq -w 1 "$N"); do
  u=siswauji$i
  curl -s -m 120 -o /dev/null -w "$u %{http_code} %{time_total}\n" -u "$u:$PASS_SISWA" \
       -T "$F" "$(dav "$u" "$u/setoran-$u-$TS.bin")" > "$OUT/$u.log" &
done
wait
selesai=$(date +%s.%N); echo "selesai: $(date +%T)"
cat "$OUT"/siswauji*.log > "$OUT/hasil-per-siswa.txt"; rm -f "$OUT"/siswauji*.log "$F"

sukses=$(awk '$2==201' "$OUT/hasil-per-siswa.txt" | wc -l)
awk '$2!=201' "$OUT/hasil-per-siswa.txt" > "$OUT/gagal.txt"
waktu=$(awk '{print $3}' "$OUT/hasil-per-siswa.txt" | sort -n | awk '{a[NR]=$1; s+=$1}
  END{p=int(NR*0.95+0.999); printf "min %.2f s | rata-rata %.2f s | p95 %.2f s | maks %.2f s", a[1], s/NR, a[p], a[NR]}')
total=$(awk -v a="$mulai" -v b="$selesai" 'BEGIN{printf "%.2f", b-a}')

echo "== pencocokan jumlah berkas di server (dilihat dari akun tutor)"
server=$(for i in $(seq -w 1 "$N"); do curl -s -u "tutor:$PASS_TUTOR" -X PROPFIND -H "Depth: 1" "$(dav tutor "siswauji$i/")"; done \
         | grep -o "setoran-siswauji[0-9]*-$TS\.bin" | sort -u | wc -l)

echo
echo "== ringkasan simulasi $TS"
echo "siswa mengunggah         : $N (berkas $KB KB per siswa)"
echo "unggahan sukses (201)    : $sukses"
echo "unggahan gagal           : $((N - sukses)) (rincian di gagal.txt)"
echo "waktu per unggahan       : $waktu"
echo "durasi total             : $total s"
echo "berkas tercatat di server: $server"
if [ "$sukses" -eq "$N" ] && [ "$server" -eq "$N" ]; then echo "HASIL: COCOK, $server dari $N setoran masuk"
else echo "HASIL: TIDAK COCOK, periksa gagal.txt"; fi
