#!/usr/bin/env python3
"""bin2hex.py <in.bin> <out.hex> [words] -- flat little-endian binary -> $readmemh words."""
import sys
src, dst = sys.argv[1], sys.argv[2]
words = int(sys.argv[3]) if len(sys.argv) > 3 else 4096
data = open(src, "rb").read()
if len(data) > 4 * words:
    sys.exit(f"bin2hex: image {len(data)} B exceeds memory {4*words} B")
data += b"\x00" * ((-len(data)) % 4)
with open(dst, "w") as f:
    for i in range(0, len(data), 4):
        f.write(f"{int.from_bytes(data[i:i+4], 'little'):08x}\n")
