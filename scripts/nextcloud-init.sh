#!/usr/bin/env bash
# Inisialisasi Nextcloud Bimbel Cerdas Mandiri. Aman dijalankan berulang kali.
# Pakai (di node manager): PASS_TUTOR='...' PASS_SISWA='...' ./scripts/nextcloud-init.sh
set -euo pipefail
: "${PASS_TUTOR:?isi PASS_TUTOR}"; : "${PASS_SISWA:?isi PASS_SISWA}"
C=$(docker ps -qf name=bimbel_nextcloud | head -1)
[ -n "$C" ] || { echo "Container Nextcloud tidak ditemukan di node ini"; exit 1; }
occ() { docker exec -u www-data "$C" php occ "$@"; }

echo "== 1. aplikasi Group folders"
occ app:enable groupfolders >/dev/null 2>&1 || occ app:install groupfolders
echo "groupfolders aktif"

echo "== 1b. cache APCu dan penguncian berkas lewat Redis (B-10)"
occ config:system:set redis host --value=redis >/dev/null
occ config:system:set redis port --value=6379 --type=integer >/dev/null
occ config:system:set memcache.local --value='\OC\Memcache\APCu' >/dev/null
occ config:system:set memcache.locking --value='\OC\Memcache\Redis' >/dev/null
echo "memcache.locking: $(occ config:system:get memcache.locking)"

echo "== 2. grup"
for g in tutor siswa; do
  if occ group:info "$g" >/dev/null 2>&1; then echo "grup $g sudah ada"; else occ group:add "$g"; fi
done

echo "== 3. akun"
buat_akun() {  # username, nama tampilan, grup, password
  if occ user:info "$1" >/dev/null 2>&1; then echo "akun $1 sudah ada"
  else docker exec -u www-data -e OC_PASS="$4" "$C" php occ user:add --password-from-env --display-name "$2" "$1"; fi
  occ group:adduser "$3" "$1" >/dev/null 2>&1 || true
}
buat_akun tutor "Tutor Bimbel" tutor "$PASS_TUTOR"
for i in 1 2 3; do buat_akun "siswa$i" "Siswa $i" siswa "$PASS_SISWA"; done

echo "== 4. folder bersama"
id_folder() {
  occ groupfolders:list --output=json | python3 -c "
import sys,json
d=json.load(sys.stdin); d=d.values() if isinstance(d,dict) else d
nama=lambda f: f.get('mount_point') or f.get('mountPoint') or f.get('name')
print(next((str(f['id']) for f in d if nama(f)=='$1'),''))"
}
buat_folder() {
  local id; id=$(id_folder "$1")
  if [ -n "$id" ]; then echo "folder $1 sudah ada (id $id)" >&2
  else id=$(occ groupfolders:create "$1"); echo "folder $1 dibuat (id $id)" >&2; fi
  [[ "$id" =~ ^[0-9]+$ ]] || { echo "GAGAL: id folder $1 tidak valid: $id" >&2; exit 1; }
  echo "$id"
}
M=$(buat_folder Materi-Bimbel)
S=$(buat_folder Setoran-Latihan)

echo "== 5. izin dasar per grup"
occ groupfolders:group "$M" tutor read write delete share
occ groupfolders:group "$M" siswa read
occ groupfolders:group "$S" tutor read write delete share
occ groupfolders:group "$S" siswa read write

echo "== 6. ACL: di akar Setoran-Latihan siswa hanya melihat; unggah lewat subfolder masing-masing (B-09)"
occ groupfolders:permissions "$S" --enable
occ groupfolders:permissions "$S" -g siswa / -- +read -create -write -delete -share

echo "== 7. ringkasan"
occ groupfolders:list
echo "izin efektif siswa1 di Setoran-Latihan:"; occ groupfolders:permissions "$S" -t -u siswa1 /

echo "== 8. setoran per siswa (B-09)"
PASS_TUTOR="$PASS_TUTOR" "$(dirname "$0")/setoran-per-siswa.sh"
