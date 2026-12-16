#!/usr/bin/env python3
"""Pack one .dtbo into a dt_table image, byte-for-byte in the layout V3/V4 shipped:
32-byte dt_table_header, one 32-byte dt_table_entry at offset 32, blob at 64,
page_size 4096, version 0, all big-endian.

  mkdtboimg.py <in.dtbo> <out.img>
"""
import struct, sys

src, dst = sys.argv[1], sys.argv[2]
blob = open(src, "rb").read()
if blob[:4] != b"\xd0\x0d\xfe\xed":
    sys.exit("%s is not an FDT blob (magic %s)" % (src, blob[:4].hex()))

HDR, ENTRY, OFF = 32, 32, 64
hdr = struct.pack(">8I", 0xD7B7AB1E, OFF + len(blob), HDR, ENTRY, 1, HDR, 4096, 0)
entry = struct.pack(">8I", len(blob), OFF, 0, 0, 0, 0, 0, 0)
out = hdr + entry + blob
assert len(out) == OFF + len(blob)
open(dst, "wb").write(out)
print("  %s: %d byte table, 1 entry of %d bytes" % (dst, len(out), len(blob)))
