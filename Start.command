#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ ! -x build/benchmark ]; then sh scripts/build-native.sh; fi
(sleep 1; open http://127.0.0.1:4173) &
exec node server.js
