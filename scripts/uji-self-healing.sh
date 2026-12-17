#!/usr/bin/env bash
# Uji self-healing portal Bimbel Cerdas Mandiri (jalankan di node manager).
#   ./scripts/uji-self-healing.sh container  -> docker kill satu container portal di node ini, ukur waktu pulih
#   ./scripts/uji-self-healing.sh node       -> pantau saat VM worker dimatikan dari laptop, ukur waktu pulih
set -uo pipefail
MODE=${1:?pilih container atau node}
SVC=${SVC:-bimbel_portal}
WORKER=${WORKER:-worker-60200124161}
BATAS=${BATAS:-300}
now(){ date +%s.%N; }
selisih(){ awk -v a="$1" -v b="$2" 'BEGIN{printf "%.1f", b-a}'; }
replika(){ docker service ls -f name="$SVC" --format '{{.Replicas}}' | awk '{print $1}'; }
hidup(){ docker service ps "$SVC" --filter desired-state=running --format '{{.Node}} {{.CurrentState}}' | awk -v w="$WORKER" '$1!=w && $2=="Running"' | wc -l; }
statusnode(){ docker node inspect "$WORKER" --format '{{.Status.State}}' 2>/dev/null; }
target=$(replika); target=${target##*/}

mulai=$(now); t_mati=""; t_turun=""; t_pulih=""; prev=""
if [ "$MODE" = container ]; then
  C=$(docker ps -q -f "name=${SVC}." | head -1)
  [ -n "$C" ] || { echo "tidak ada container $SVC di node ini"; exit 1; }
  echo "$(date +%T) docker kill $(docker inspect -f '{{.Name}}' "$C" | tr -d /)"
  docker kill "$C" >/dev/null; t_mati=$(now)
else
  echo "$(date +%T) siap. Matikan VM worker dari laptop sekarang."
fi
while :; do
  r=$(replika); n=$(statusnode); h=$(hidup); t=$(now)
  s="replika=$r worker=$n sehat_di_node_hidup=$h"
  [ "$s" != "$prev" ] && { echo "$(date +%T) $s"; prev=$s; }
  if [ "$MODE" = node ] && [ -z "$t_mati" ] && [ "$n" != ready ]; then t_mati=$t; echo "   -> worker terdeteksi mati"; fi
  if [ "$MODE" = node ]; then
    if [ -n "$t_mati" ] && [ "$h" -ge "$target" ]; then t_turun=$t_mati; t_pulih=$t; break; fi
  else
    if [ -n "$t_mati" ] && [ -z "$t_turun" ] && [ "${r%%/*}" != "$target" ]; then t_turun=$t; fi
    if [ -n "$t_turun" ] && [ "${r%%/*}" = "$target" ]; then t_pulih=$t; break; fi
  fi
  [ "$(selisih "$mulai" "$t" | cut -d. -f1)" -ge "$BATAS" ] && { echo "batas waktu habis"; exit 1; }
  sleep 0.5
done
echo
echo "== hasil uji $MODE"
echo "replika berkurang setelah : $(selisih "$t_mati" "$t_turun") detik"
echo "replika pulih $target/$target setelah: $(selisih "$t_mati" "$t_pulih") detik"
[ "$MODE" = node ] && echo "(dihitung sejak manager mendeteksi worker mati)"
docker service ps "$SVC" --filter desired-state=running --format 'table {{.Name}}\t{{.Node}}\t{{.CurrentState}}'
