#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
iverilog -g2012 -s system_tb -o build/test rtl/core.v rtl/controller.v tests/system_tb.v
vvp build/test
iverilog -g2012 -s uart_tb -o build/uart-test rtl/uart.v tests/uart_tb.v
vvp build/uart-test
python3 -m unittest discover -s tests -v
iverilog -g2012 -s video_tb -o build/video-test rtl/core.v rtl/video.v tests/video_tb.v
vvp build/video-test
