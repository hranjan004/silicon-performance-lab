#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
mkdir -p runtime/build/v2
for lanes in 1 2 4 8; do
  iverilog -g2012 -s vector_tb -Pvector_tb.LANES=$lanes -o runtime/build/v2/vector runtime/v2/rtl/vector.v runtime/v2/tests/vector_tb.v
  vvp runtime/build/v2/vector
done
iverilog -g2012 -s link_tb -o runtime/build/v2/link runtime/v2/rtl/*.v runtime/rtl/ram_fifo.v runtime/v2/tests/link_tb.v
vvp runtime/build/v2/link
iverilog -g2012 -s vector_queue_tb -o runtime/build/v2/queue runtime/v2/rtl/vector.v runtime/v2/rtl/queue.v runtime/rtl/ram_fifo.v runtime/v2/tests/queue_tb.v
vvp runtime/build/v2/queue
