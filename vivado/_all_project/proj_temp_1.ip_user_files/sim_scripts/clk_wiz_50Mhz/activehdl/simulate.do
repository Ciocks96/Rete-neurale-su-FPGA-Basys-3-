transcript off
onbreak {quit -force}
onerror {quit -force}
transcript on

asim +access +r +m+clk_wiz_50Mhz  -L xil_defaultlib -L unisims_ver -L unimacro_ver -L secureip -O5 xil_defaultlib.clk_wiz_50Mhz xil_defaultlib.glbl

do {clk_wiz_50Mhz.udo}

run 1000ns

endsim

quit -force
