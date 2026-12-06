#!/usr/bin/env bash
# =============================================================================
#  tools/wp5_dual.sh — WP5 (révision JSA, R1.4/R3.3) : deux slots en alerte
#
#    tools/wp5_dual.sh [graines malveillantes] [graines saines]
#    défaut : "1 2 3 4 5 6" et "101 102 103"
#
#  Pour chaque graine malveillante, DEUX campagnes E3 dans la même session :
#    TEM  témoin, comme le lot publié du 18/09 (LHA à la référence) ;
#    DUAL même graine, borne de débit du LHA abaissée à 3 (-DE3_LHA_THRESH=3) :
#         le LHA alerte pendant toute la trace pendant que le MHA attaque.
#  Pour chaque graine saine, une campagne DUAL : MHA honnête, LHA en alerte.
#
#  CE QU'ON ATTEND (et ce qui serait un résultat négatif à publier tel quel) :
#    - malveillantes : restr et ban du MHA identiques entre TEM et DUAL, à un
#      pas près au plus (le LHA bloqué change le bus) ;
#    - saines : resserres=0 pour le MHA, alors que le LHA est restreint ;
#    - DUAL : le LHA classé pour son seul compte (restr1, ban1, etat1).
#
#  Exige un bitstream ≥ v18 (registre 0x110) ; le v19 en carte convient.
#  Réglages du lot publié : -O0, CTRL 0x731 (-DARMOR_BFATE=1), hystérésis.
#  Le bitstream doit être chargé AVANT (tools/program_fpga.sh, deux fois).
#
#  Sortie : une ligne CSV par campagne sur stdout, et le même contenu dans
#  results/mesures_<date>_wp5dual.csv.
# =============================================================================
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MAL="${1:-1 2 3 4 5 6}"
SAIN="${2:-101 102 103}"
E3="-DBENCH_ASOS_E3 -DASOS_HYST=1 -DARMOR_BFATE=1"
OUT="results/mesures_$(date +%F)_wp5dual${TAG:+_$TAG}.csv"   # TAG= : un fichier par tour

echo "cond,graine,type,journal,vMAGIC,ctrl_w1,t0,restr,ban,dma_sain,simple_sain,tempete,msi,evasion,resserres,tenus,seuil1,pas_alerte1,etat1,banni1,score1_max,politiques1,restr1,ban1,eval1_moy,eval1_max,eval2_moy,eval2_max" | tee "$OUT"

run() {   # run <cond> <graine> <kind> [flags...]
    local cond="$1" seed="$2" kind="$3"; shift 3
    local line L f d
    line=$(OPT_LEVEL=0 tools/campagne.sh "WP5_${cond}_s${seed}" 1 \
           "$E3 -DE3_KIND=$kind -DE3_SEED=$seed $*" | tail -1)
    L="results/$(echo "$line" | cut -d, -f3)"
    if [[ ! -s "$L" ]]; then
        echo "$cond,$seed,ECHEC,$line" | tee -a "$OUT"; return
    fi
    local mg ctrl
    mg=$(echo "$line" | cut -d, -f4)
    ctrl=$(grep -m1 "DEUX SLOTS EN ALERTE" "$L" | tr -d '\r' | grep -oE "0x[0-9a-f]+$")
    f=$(grep -m1 "^# E3-FIN" "$L" | tr -d '\r' | sed -E 's/^# E3-FIN,//; s/[a-z_0-9]+=//g' | cut -d, -f2-)
    d=$(grep -m1 "^# E3-DUAL" "$L" | tr -d '\r' | sed -E 's/^# E3-DUAL,//; s/[a-z_0-9]+=//g' | cut -d, -f2-)
    [[ -z "$d" ]] && d=",,,,,,,,,,,"   # 12 champs vides
    #  $f commence par le type (sain/malveillant), puis t0 ... tenus.
    echo "$cond,$seed,${f%%,*},$(basename "$L"),$mg,${ctrl:-ref},${f#*,},$d" | tee -a "$OUT"
}

for s in $MAL;  do run TEM  "$s" 1; run DUAL "$s" 1 -DE3_LHA_THRESH=3; done
for s in $SAIN; do
    [[ -n "${TEM_SAIN:-}" ]] && run TEM "$s" 0   # TEM_SAIN=1 : témoin aussi pour les saines
    run DUAL "$s" 0 -DE3_LHA_THRESH=3
done

echo "# écrit : $OUT" >&2
