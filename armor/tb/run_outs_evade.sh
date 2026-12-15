#!/usr/bin/env bash
# =============================================================================
#  Banc xsim du moniteur d'en-vol : contournement par pauses > 255 cycles
#  (revision JSA). Wrapper ARMOR seul, maitre scripte, aval qui garde jusqu'a
#  DN_AROUT lectures tant que leur reponse n'est pas prise.
#
#  Usage : ./run_outs_evade.sh            les six cas de reference
#          ./run_outs_evade.sh <plusargs>  un cas, ex. PAUSE=300 OPTS=17200
#
#  OPTS = bits de CTRL ajoutes a ENFORCE :
#      816 = WSKID|FRESH|RHOLD|WFATE : CTRL 0x331, la reference sur carte
#    17200 = 816 | CTRL[14] OUTS_FIX : CTRL 0x4331
#  CVA6=<chemin> si le sous-module cva6 n'est pas initialise ici.
# =============================================================================
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
CVA6="${CVA6:-$ROOT/cva6}"
ARMOR="$ROOT/armor"
WORK="$HERE/work_outs"

VIVADO_SETTINGS="${VIVADO_SETTINGS:-/tools/Xilinx/Vivado/2022.2/settings64.sh}"
if ! command -v xvlog >/dev/null 2>&1; then
    # shellcheck disable=SC1090
    source "$VIVADO_SETTINGS" >/dev/null
fi

rm -rf "$WORK"; mkdir -p "$WORK"; cd "$WORK"

xvlog -sv --nolog -d BENCH_PROFILE \
    -i "$CVA6/core/include" -i "$ARMOR/Include" \
    -i "$CVA6/vendor/pulp-platform/axi/include" \
    -i "$CVA6/vendor/pulp-platform/common_cells/include" \
    "$CVA6/core/include/cv64a6_imafdc_sv39_config_pkg.sv" \
    "$CVA6/core/include/riscv_pkg.sv" \
    "$CVA6/core/include/ariane_dm_pkg.sv" \
    "$CVA6/core/include/ariane_pkg.sv" \
    "$CVA6/vendor/pulp-platform/axi/src/axi_pkg.sv" \
    "$CVA6/corev_apu/riscv-dbg/src/dm_pkg.sv" \
    "$CVA6/corev_apu/tb/ariane_soc_pkg.sv" \
    "$CVA6/corev_apu/tb/ariane_axi_soc_pkg.sv" \
    "$CVA6/core/include/axi_intf.sv" \
    "$ARMOR/SRC/ADDR_extractor.sv" "$ARMOR/SRC/ID_extractor.sv" \
    "$ARMOR/SRC/Interrupt_detector.sv" "$ARMOR/SRC/Delay_inserter.sv" \
    "$ARMOR/SRC/id_comparator.sv" "$ARMOR/SRC/interrupt_monitor.sv" \
    "$ARMOR/SRC/outs_req_flow_monitor.sv" "$ARMOR/SRC/request_flow_monitor.sv" \
    "$ARMOR/SRC/w_skid_buffer.sv" "$ARMOR/SRC/request_manager.sv" \
    "$ARMOR/SRC/response_manager.sv" "$ARMOR/SRC/security_monitor.sv" \
    "$ARMOR/SRC/wrapper.sv" "$HERE/tb_outs_evade.sv" > xvlog.log 2>&1 \
    || { tail -30 xvlog.log; exit 1; }
xelab -debug typical --nolog -timescale 1ns/1ps -s snap tb_outs_evade >/dev/null

run() {
    local args=()
    for a in "$@"; do args+=("-testplusarg" "$a"); done
    xsim snap --nolog --runall "${args[@]}" | grep -E "RESULTAT|CSR 0x40"
}

if [[ $# -gt 0 ]]; then
    run "$@"
else
    # Attaquant sous la borne de debit (une lecture tous les ~18 cycles), qui ne
    # prend jamais ses reponses ; aval de grande capacite.
    for opts in 816 17200; do
        for p in 0 200 300; do
            run GAP=15 PAUSE=$p NBURST=10 DN_AROUT=1000 OPTS=$opts
        done
    done
    # Maitre honnete (prend ses reponses), correctif actif : aucun verdict OUTS.
    run HOLD=0 GAP=15 PAUSE=300 NBURST=10 DN_AROUT=1000 OPTS=17200
fi
