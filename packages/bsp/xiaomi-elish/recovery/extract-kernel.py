#!/usr/bin/python3
# SPDX-License-Identifier: GPL-2.0
"""Extract an ARM64 Image from the installed Stubble UKI and EFI zboot wrapper."""
import gzip
import lzma
from pathlib import Path
import struct
import sys


def extract(data):
    for _ in range(4):
        if len(data) < 64:
            raise ValueError("Truncated kernel")
        if data[56:60] == b"ARM\x64":
            if max(len(data), struct.unpack_from("<Q", data, 16)[0]) > 128 * 1024 * 1024:
                raise ValueError("ARM64 Image exceeds the U-Boot extraction buffer")
            return data
        if data[:2] != b"MZ":
            raise ValueError("Expected ARM64 Image, EFI zboot or a Stubble UKI")
        if data[4:8] == b"zimg":
            offset, size = struct.unpack_from("<II", data, 8)
            compression = data[24:32].rstrip(b"\0")
            payload = data[offset:offset + size]
            if len(payload) != size:
                raise ValueError("Truncated EFI zboot payload")
            if compression == b"gzip":
                data = gzip.decompress(payload)
            elif compression in (b"xz", b"lzma"):
                data = lzma.decompress(payload)
            else:
                raise ValueError(f"Unsupported EFI zboot compression: {compression!r}")
            continue
        pe = struct.unpack_from("<I", data, 60)[0]
        if data[pe:pe + 4] != b"PE\0\0":
            raise ValueError("Invalid PE header")
        count = struct.unpack_from("<H", data, pe + 6)[0]
        optional_size = struct.unpack_from("<H", data, pe + 20)[0]
        sections = pe + 24 + optional_size
        for i in range(count):
            section = sections + i * 40
            if data[section:section + 8].rstrip(b"\0") == b".linux":
                size, _, raw_size, offset = struct.unpack_from("<4I", data, section + 8)
                if size > raw_size or offset + size > len(data):
                    raise ValueError("Truncated UKI .linux section")
                data = data[offset:offset + size]
                break
        else:
            raise ValueError("UKI has no .linux section")
    raise ValueError("Too many kernel wrappers")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: extract-kernel.py <vmlinuz> <Image>")
    try:
        Path(sys.argv[2]).write_bytes(extract(Path(sys.argv[1]).read_bytes()))
    except (ValueError, OSError, struct.error) as error:
        sys.exit(str(error))
