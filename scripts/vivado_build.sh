#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v vivado >/dev/null 2>&1 || { echo "Vivado not found in PATH (install Vivado ML Standard; free for xc7a35t). Nothing was built."; exit 2; }
(cd programs && make demo)
mkdir -p vivado/out
vivado -mode batch -nojournal -log vivado/out/build.log -source vivado/build.tcl -tclargs "${1:-programs/build/demo/demo.hex}"
