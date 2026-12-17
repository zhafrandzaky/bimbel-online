#!/usr/bin/env bash
# Perbaikan B-09: setiap anggota grup siswa mendapat subfolder Setoran-Latihan/<username> yang hanya bisa
# dilihat dan diisi pemiliknya (unggah saja). Siswa lain tidak bisa melihatnya, tutor melihat semuanya.
# Berkas lepas di akar Setoran-Latihan dipindah ke _arsip-uji yang tidak terlihat oleh siswa. Aman diulang.
# Pakai (di node manager): PASS_TUTOR='...' ./scripts/setoran-per-siswa.sh
set -euo pipefail
: "${PASS_TUTOR:?isi PASS_TUTOR}"
C=$(docker ps -qf name=bimbel_nextcloud | head -1)
[ -n "$C" ] || { echo "Container Nextcloud tidak ditemukan di node ini"; exit 1; }
occ() { docker exec -u www-data "$C" php occ "$@"; }
DAV="http://192.168.122.100:8080/remote.php/dav/files/tutor/Setoran-Latihan"
T=(-s -u "tutor:$PASS_TUTOR")
daftar() {  # cetak "D nama" untuk folder dan "F nama" untuk berkas di akar Setoran-Latihan
  curl "${T[@]}" -X PROPFIND -H "Depth: 1" "$DAV/" | python3 -c '
import sys,re,urllib.parse
x=sys.stdin.read()
for r in re.findall(r"<d:response>(.*?)</d:response>",x,re.S)[1:]:
    n=urllib.parse.unquote(re.search(r"<d:href>(.*?)</d:href>",r).group(1)).rstrip("/").split("/")[-1]
    print(("D " if "<d:collection/>" in r else "F ")+n)'
}
S=$(occ groupfolders:list --output=json | python3 -c "
import sys,json
d=json.load(sys.stdin); d=d.values() if isinstance(d,dict) else d
print(next(str(f['id']) for f in d if (f.get('mountPoint') or f.get('mount_point'))=='Setoran-Latihan'))")
echo "folder Setoran-Latihan id $S"

echo "== 1. akar: siswa hanya melihat isi, tidak bisa mengunggah langsung"
occ groupfolders:permissions "$S" --enable >/dev/null 2>&1 || true
occ groupfolders:permissions "$S" -g siswa / -- +read -create -write -delete -share >/dev/null

echo "== 2. pindahkan berkas lepas di akar ke _arsip-uji"
curl "${T[@]}" -o /dev/null -X MKCOL "$DAV/_arsip-uji/"
occ groupfolders:permissions "$S" -g siswa _arsip-uji -- -read >/dev/null
pindah=0
while read -r jenis nama; do
  [ "$jenis" = F ] || continue
  curl "${T[@]}" -o /dev/null -X MOVE -H "Destination: $DAV/_arsip-uji/$nama" "$DAV/$nama" && pindah=$((pindah+1))
done < <(daftar)
echo "berkas dipindah: $pindah"

echo "== 3. subfolder per siswa"
SISWA=$(occ group:list --output=json | python3 -c 'import sys,json; print(" ".join(sorted(json.load(sys.stdin).get("siswa",[]))))')
baru=0
for u in $SISWA; do
  k=$(curl "${T[@]}" -o /dev/null -w '%{http_code}' -X MKCOL "$DAV/$u/"); [ "$k" = 201 ] && baru=$((baru+1))
done
echo "siswa: $(wc -w <<<"$SISWA"), folder baru: $baru"
docker exec -u www-data -e S="$S" -e SISWA="$SISWA" "$C" sh -c '
  for u in $SISWA; do
    php occ groupfolders:permissions "$S" -g siswa "$u" -- -read >/dev/null
    php occ groupfolders:permissions "$S" -u "$u" "$u" -- +read +create -write -delete -share >/dev/null
  done'
echo "izin per siswa diterapkan"

echo "== 4. cek"
echo "isi akar dilihat tutor: $(daftar | awk '$1=="D"' | wc -l) folder, $(daftar | awk '$1=="F"' | wc -l) berkas"
echo "siswa2 di folder siswa2 : $(occ groupfolders:permissions "$S" -t -u siswa2 siswa2 | tail -1)"
echo "siswa2 di folder siswa1 : $(occ groupfolders:permissions "$S" -t -u siswa2 siswa1 | tail -1)"
echo "siswa2 di akar          : $(occ groupfolders:permissions "$S" -t -u siswa2 / | tail -1)"
echo "tutor di folder siswa1  : $(occ groupfolders:permissions "$S" -t -u tutor siswa1 | tail -1)"
