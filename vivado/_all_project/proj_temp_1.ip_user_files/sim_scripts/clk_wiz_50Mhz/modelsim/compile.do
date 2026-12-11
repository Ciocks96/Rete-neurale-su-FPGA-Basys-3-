vlib modelsim_lib/work
vlib modelsim_lib/msim

vlib modelsim_lib/msim/xil_defaultlib

vmap xil_defaultlib modelsim_lib/msim/xil_defaultlib

vlog -work xil_defaultlib  -incr -mfcu  "+incdir+../../../ipstatic" \
"../../../ip/clk_wiz_50Mhz/clk_wiz_50Mhz_clk_wiz.v" \
"../../../ip/clk_wiz_50Mhz/clk_wiz_50Mhz.v" \


vlog -work xil_defaultlib \
"glbl.v"

