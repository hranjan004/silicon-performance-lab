#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/rtl
for bits in 1 2 4 8; do
  iverilog -g2012 -s fifo_tb -P fifo_tb.ADDR_BITS="$bits" -o build/rtl/fifo-test rtl/ram_fifo.v rtl/tests/fifo_tb.v
  vvp build/rtl/fifo-test
done
iverilog -g2012 -s queue_tb -o build/rtl/queue-test rtl/ram_fifo.v rtl/kernel_rom.v rtl/queued_accelerator.v ../backends/icebreaker/rtl/core.v rtl/tests/queue_tb.v
vvp build/rtl/queue-test
