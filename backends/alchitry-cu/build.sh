#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build bin
sh test.sh
yosys -p 'read_verilog rtl/*.v; synth_ice40 -top top -json build/cu-v2.json' > build/synthesis.log
nextpnr-ice40 --hx8k --package cb132 --json build/cu-v2.json --pcf cu-v2.pcf --asc build/cu-v2.asc --freq 25 --report build/timing.json > build/place-route.log 2>&1
icepack build/cu-v2.asc bin/cu-v2-25mhz.bin
shasum -a 256 bin/cu-v2-25mhz.bin > bin/SHA256SUMS
