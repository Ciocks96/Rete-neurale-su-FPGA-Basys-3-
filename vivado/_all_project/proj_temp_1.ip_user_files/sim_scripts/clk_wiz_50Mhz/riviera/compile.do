transcript off
onbreak {quit -force}
onerror {quit -force}
transcript on

vlib work
vmap -link {C:/Users/salte/Desktop/art-lab/Lab_embedded/proj_temp_1/proj_temp_1.cache/compile_simlib/riviera}
vlib riviera/xil_defaultlib

vlog -work xil_defaultlib  -incr -v2k5 "+incdir+../../../ipstatic" -l xil_defaultlib \
"../../../ip/clk_wiz_50Mhz/clk_wiz_50Mhz_clk_wiz.v" \
"../../../ip/clk_wiz_50Mhz/clk_wiz_50Mhz.v" \


vlog -work xil_defaultlib \
"glbl.v"

