#!/usr/bin/env bash
# Buat akun siswa uji siswauji01..N di grup siswa untuk simulasi unggah massal. Aman dijalankan ulang.
# Pakai (di node manager): PASS_SISWA='...' ./scripts/buat-siswa-uji.sh [jumlah, bawaan 50]
set -euo pipefail
N=${1:-50}
: "${PASS_SISWA:?isi PASS_SISWA}"
C=$(docker ps -qf name=bimbel_nextcloud | head -1)
[ -n "$C" ] || { echo "Container Nextcloud tidak ditemukan di node ini"; exit 1; }
occ() { docker exec -u www-data "$C" php occ "$@"; }

# akun uji tidak perlu berkas contoh bawaan Nextcloud (hemat disk dan waktu)
occ config:system:set skeletondirectory --value='' >/dev/null
echo "berkas contoh bawaan untuk akun baru dimatikan"

docker exec -u www-data -e OC_PASS="$PASS_SISWA" -e N="$N" "$C" sh -c '
  dibuat=0; ada=0
  for i in $(seq -w 1 "$N"); do
    u=siswauji$i
    if php occ user:info "$u" >/dev/null 2>&1; then ada=$((ada+1))
    else php occ user:add --password-from-env --display-name "Siswa Uji $i" --group siswa "$u" >/dev/null && dibuat=$((dibuat+1)); fi
  done
  echo "akun dibuat: $dibuat, sudah ada: $ada"'

occ group:list --output=json | python3 -c '
import json,sys
s=json.load(sys.stdin).get("siswa",[])
print("anggota grup siswa:", len(s), "| siswauji:", sum(1 for u in s if u.startswith("siswauji")))'
