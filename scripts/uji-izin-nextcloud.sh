#!/usr/bin/env bash
# Uji izin Nextcloud sebagai peserta lewat WebDAV, dijalankan dari perangkat di luar cluster.
# Pakai: PASS_SISWA='...' PASS_TUTOR='...' ./uji-izin-nextcloud.sh
set -uo pipefail
NC=${NC:-http://192.168.122.100:8080}
: "${PASS_SISWA:?isi PASS_SISWA}"; : "${PASS_TUTOR:?isi PASS_TUTOR}"
S=${SISWA:-siswa2}
TS=$(date +%Y%m%d-%H%M%S)
F=$(mktemp); echo "berkas uji izin $TS" > "$F"; trap 'rm -f "$F"' EXIT
dav(){ echo "$NC/remote.php/dav/files/$1/$2"; }
kode(){ curl -s -o /dev/null -w '%{http_code}' "$@"; }
n=0; lulus=0
uji(){ n=$((n+1)); if [ "$3" = "$2" ] || { [ "$2" = 4xx ] && [ "${3:0:1}" = 4 ]; }; then h=LULUS; lulus=$((lulus+1)); else h=TIDAK; fi
       printf '| %d | %s | %s | %s | %s |\n' "$n" "$1" "$2" "$3" "$h"; }
SET="Setoran-Latihan/$S/setoran-$S-$TS.txt"
echo "Uji izin Nextcloud $(date '+%F %T') dari $(hostname), peserta: $S"
echo "| No | Skenario | Diharapkan (HTTP) | Nyata (HTTP) | Hasil |"
echo "|---|---|---|---|---|"
uji "$S unggah berkas baru ke folder setorannya sendiri"         201 "$(kode -u "$S:$PASS_SISWA" -T "$F" "$(dav "$S" "$SET")")"
uji "$S unggah berkas ke Materi-Bimbel (dilarang)"      403 "$(kode -u "$S:$PASS_SISWA" -T "$F" "$(dav "$S" "Materi-Bimbel/coba-$S-$TS.txt")")"
uji "$S unduh materi dari Materi-Bimbel"                200 "$(kode -u "$S:$PASS_SISWA" "$(dav "$S" Materi-Bimbel/materi-pekan1.txt)")"
uji "$S hapus materi di Materi-Bimbel (dilarang)"       403 "$(kode -u "$S:$PASS_SISWA" -X DELETE "$(dav "$S" Materi-Bimbel/materi-pekan1.txt)")"
uji "$S menimpa setorannya sendiri (dilarang)"          403 "$(kode -u "$S:$PASS_SISWA" -T "$F" "$(dav "$S" "$SET")")"
uji "$S hapus setorannya sendiri (dilarang)"            403 "$(kode -u "$S:$PASS_SISWA" -X DELETE "$(dav "$S" "$SET")")"
uji "$S unggah langsung ke akar Setoran-Latihan (dilarang, B-09)"  4xx "$(kode -u "$S:$PASS_SISWA" -T "$F" "$(dav "$S" "Setoran-Latihan/coba-$S-$TS.txt")")"
uji "$S melihat folder setoran siswa1 (dilarang, B-09)"        4xx "$(kode -u "$S:$PASS_SISWA" -X PROPFIND -H "Depth: 1" "$(dav "$S" Setoran-Latihan/siswa1/)")"
uji "$S unggah ke folder setoran siswa1 (dilarang, B-09)"      4xx "$(kode -u "$S:$PASS_SISWA" -T "$F" "$(dav "$S" "Setoran-Latihan/siswa1/titip-$S-$TS.txt")")"
uji "akses dengan password salah ditolak"               401 "$(kode -u "$S:salah" "$(dav "$S" Setoran-Latihan/)" -X PROPFIND)"
uji "tutor unggah materi baru ke Materi-Bimbel"         201 "$(kode -u "tutor:$PASS_TUTOR" -T "$F" "$(dav tutor "Materi-Bimbel/materi-uji-$TS.txt")")"
uji "tutor membaca setoran $S di Setoran-Latihan"       200 "$(kode -u "tutor:$PASS_TUTOR" "$(dav tutor "$SET")")"
echo
echo "lulus $lulus dari $n skenario"
