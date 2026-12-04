#!/bin/bash
# Simula i testbench VHDL con nvc (simulatore gratuito, sul Mac: brew install nvc).
# Stesso VHDL-93 che usa Vivado per default.
#
# Uso (dalla cartella vhdl/):
#   ./simula.sh                  tutti i testbench
#   ./simula.sh tb_rete          solo quello
#   ./simula.sh tb_rete --onde   in più salva le forme d'onda in ../.sim/tb_rete.fst
#                                (si aprono con GTKWave o Surfer)
set -e
cd "$(dirname "$0")"

FILE="rete_pkg.vhd mac.vhd relu_sat.vhd argmax.vhd rete.vhd
      uart_rx.vhd frame_rx.vhd top.vhd
      tb_mac.vhd tb_relu_sat.vhd tb_argmax.vhd tb_rete.vhd tb_top.vhd"
TESTBENCH="tb_mac tb_relu_sat tb_argmax tb_rete tb_top"
# --ieee-warnings=off-at-0: nasconde gli avvisi "metavalue detected" del solo
# istante 0, quando i segnali non hanno ancora un valore (innocui); quelli
# successivi restano visibili.
NVC="nvc --std=1993 --ieee-warnings=off-at-0 --work=work:../.sim/work"

mkdir -p ../.sim
$NVC -a $FILE                       # compila tutti i file

[ -n "$1" ] && TESTBENCH="$1"
for tb in $TESTBENCH; do
  echo "=== $tb"
  if [ "$2" = "--onde" ]; then
    $NVC -e "$tb" -r --wave="../.sim/$tb.fst"
  else
    $NVC -e "$tb" -r
  fi
done
