#!/usr/bin/env bash
# Stress test portal Bimbel Cerdas Mandiri dari luar cluster dengan oha.
# Pakai: ./stress-test.sh <jumlah_replika_saat_ini> [url]
# Variabel opsional: DUR (bawaan 30s), LEVELS (bawaan "10 50 200"), OUT (bawaan hasil-stress)
set -euo pipefail
R=${1:?isi jumlah replika portal saat ini}
URL=${2:-http://192.168.122.100:4001/login}
DUR=${DUR:-30s}
LEVELS=${LEVELS:-"10 50 200"}
OUT=${OUT:-hasil-stress}
mkdir -p "$OUT"
CSV="$OUT/ringkasan.csv"
[ -f "$CSV" ] || echo "replika,koneksi,durasi,rps,rata2_ms,p95_ms,sukses_persen,total_request" > "$CSV"

# ubah angka berunit (ms, sec, us) menjadi milidetik
ke_ms() { awk -v v="$1" -v u="$2" 'BEGIN{ if(u~/^s/) v*=1000; else if(u~/^(us|µs)/) v/=1000; printf "%.2f", v }'; }

echo "pemanasan..."; oha -n 300 -c 10 --no-tui "$URL" >/dev/null
for C in $LEVELS; do
  F="$OUT/r${R}-c${C}.txt"
  echo "== replika $R | koneksi $C | durasi $DUR"
  oha -z "$DUR" -c "$C" -w --no-tui "$URL" > "$F"
  rps=$(awk '/Requests\/sec:/{printf "%.1f",$2}' "$F")
  read -r av au < <(awk '/Average:/{print $2,$3; exit}' "$F")
  read -r pv pu < <(awk '/95.00% in/{print $3,$4; exit}' "$F")
  ok=$(awk '/Success rate:/{gsub("%","",$3); print $3}' "$F")
  tot=$(awk '/\[[0-9]+\] [0-9]+ responses/{gsub(/[\[\]]/,"",$1); s+=$2} END{print s+0}' "$F")
  baris="$R,$C,$DUR,$rps,$(ke_ms "$av" "$au"),$(ke_ms "$pv" "$pu"),$ok,$tot"
  echo "$baris" | tee -a "$CSV"
  sleep 10
done
