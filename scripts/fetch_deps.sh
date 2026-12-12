#!/usr/bin/env bash
# Fetch the official RISC-V ISA tests (riscv-tests, BSD-3-Clause) into third_party/ (pinned).
set -euo pipefail
cd "$(dirname "$0")/.."
REV=61d7d4863db26c864aeeb84c8381b614b762085e
mkdir -p third_party
[ -d third_party/riscv-tests/.git ] || git clone -q https://github.com/riscv-software-src/riscv-tests.git third_party/riscv-tests
git -C third_party/riscv-tests fetch -q --depth 1 origin $REV 2>/dev/null || true
git -C third_party/riscv-tests checkout -q $REV
echo "riscv-tests @ $(git -C third_party/riscv-tests rev-parse --short HEAD)"
