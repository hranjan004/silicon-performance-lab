#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build .swift-cache
xcrun swiftc -O -parse-as-library -framework CoreML native/Benchmark.swift -o build/benchmark -module-cache-path .swift-cache
xcrun swiftc -O -framework Metal -framework CoreML native/Hardware.swift -o build/hardware -module-cache-path .swift-cache
