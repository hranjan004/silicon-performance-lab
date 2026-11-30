#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build bin
sh test.sh
yosys -p 'read_verilog rtl/*.v; synth_ice40 -top top -json build/icebreaker.json' > build/synthesis.log
nextpnr-ice40 --up5k --package sg48 --json build/icebreaker.json --pcf icebreaker-v1.1a.pcf --asc build/icebreaker.asc --freq 25.125 --report build/timing.json > build/place-route.log 2>&1
icepack build/icebreaker.asc bin/icebreaker-v1.1a-dvi12.bin
shasum -a 256 bin/icebreaker-v1.1a-dvi12.bin > bin/SHA256SUMS
python3 record_build.py
