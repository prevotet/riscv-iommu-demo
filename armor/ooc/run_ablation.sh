#!/usr/bin/env bash
#  Cout de chaque mecanisme du wrapper par ABLATION CUMULATIVE (tbl:mechcost,
#  R1.2 de la revision JSA). ~5 min sur 24 coeurs. Exige la licence (xc7k325t).
#
#  Chaque etape retire un mecanisme DE PLUS que la precedente, dans l'ordre
#  inverse des dependances (B_FATE suppose W_FATE et W_SKID, etc.) : l'ecart
#  entre deux etapes est le cout du mecanisme retire, et les ecarts somment
#  exactement au total. Base de depart : la configuration publiee (« noobs »,
#  1 637 LUT / 1 151 FF). Bits de CTRL : voir CtrlKeep dans wrapper.sv.
#
#    1_legacy   modes inutilises par la configuration evaluee (AWFIX, TXBLK, WCAP)
#    2_shallowq files de sort a leur profondeur d'origine (deep response queue)
#    3_bfate    sort de chaque ecriture cote B
#    4_wfate    sort de chaque AW (avec 3 : per-write response fate)
#    5_rhold    response hold
#    6_fresh    fresh identity verdict
#    7_wskid    etage de capture W -- reste : comparateur, moniteurs, registres
#
#  Rapports : armor/ooc/ooc_utilization{,_hier}_abl_<etape>.rpt, et le
#  resume ablation.txt.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export XILINXD_LICENSE_FILE="${XILINXD_LICENSE_FILE:-/home/jc/Xilinx.lic}"
source "${VIVADO_SETTINGS:-/tools/Xilinx/Vivado/2022.2/settings64.sh}"
OOC="$ROOT/armor/ooc"
JOBS="${JOBS:-4}"

STEPS=(
    "abl_0_ref"
    "abl_1_legacy   ARMOR_CTRL_KEEP=1847"
    "abl_2_shallowq ARMOR_CTRL_KEEP=1847 ARMOR_SHALLOW_Q"
    "abl_3_bfate    ARMOR_CTRL_KEEP=823  ARMOR_SHALLOW_Q"
    "abl_4_wfate    ARMOR_CTRL_KEEP=311  ARMOR_SHALLOW_Q"
    "abl_5_rhold    ARMOR_CTRL_KEEP=55   ARMOR_SHALLOW_Q"
    "abl_6_fresh    ARMOR_CTRL_KEEP=23   ARMOR_SHALLOW_Q"
    "abl_7_wskid    ARMOR_CTRL_KEEP=7    ARMOR_SHALLOW_Q"
)

#  Un repertoire de travail par synthese : Vivado ecrit .Xil/ dans le
#  repertoire courant, et deux runs paralleles s'y marcheraient dessus.
run_step() {
    local tag=$1; shift
    local wd; wd=$(mktemp -d)
    ( cd "$wd" && vivado -mode batch -nojournal -nolog \
          -source "$OOC/run_ooc.tcl" -tclargs "$ROOT" "$tag" "$@" ) \
        > "$OOC/ablation_$tag.log" 2>&1
    rm -rf "$wd"
}
export -f run_step
export ROOT OOC

for s in "${STEPS[@]}"; do echo "$s"; done \
    | xargs -P "$JOBS" -L 1 bash -c 'run_step "$@"' _

#  Resume : total de chaque etape et ecart a la precedente.
{
    printf "%-16s %6s %6s %7s %7s\n" etape LUT FF dLUT dFF
    prev_l=""; prev_f=""
    for s in "${STEPS[@]}"; do
        tag=${s%% *}
        rpt="$OOC/ooc_utilization_$tag.rpt"
        l=$(awk -F'|' '/^\| Slice LUTs/      {gsub(/ /,"",$3); print $3}' "$rpt")
        f=$(awk -F'|' '/^\| Slice Registers/ {gsub(/ /,"",$3); print $3}' "$rpt")
        if [[ -n $prev_l ]]; then
            printf "%-16s %6d %6d %7d %7d\n" "$tag" "$l" "$f" $((prev_l - l)) $((prev_f - f))
        else
            printf "%-16s %6d %6d %7s %7s\n" "$tag" "$l" "$f" - -
        fi
        prev_l=$l; prev_f=$f
    done
} | tee "$OOC/ablation.txt"
