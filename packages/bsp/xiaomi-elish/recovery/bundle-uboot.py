#!/usr/bin/python3
# SPDX-License-Identifier: GPL-2.0
"""Attach a recovery FIT as the ramdisk of an Elish Android v0 boot image."""
import hashlib
from pathlib import Path
import struct
import sys


def bundle(base, recovery, output):
    image = Path(base).read_bytes()
    payload = Path(recovery).read_bytes()
    if len(image) < 4096 or image[:8] != b"ANDROID!":
        raise ValueError("Expected an Android boot image")
    kernel_size = struct.unpack_from("<I", image, 8)[0]
    page_size, header_version = struct.unpack_from("<II", image, 36)
    second_size = struct.unpack_from("<I", image, 24)[0]
    if page_size != 4096 or header_version != 0 or second_size:
        raise ValueError("Expected header v0, 4096-byte pages and no second stage")
    kernel = image[4096:4096 + kernel_size]
    if not kernel_size or len(kernel) != kernel_size:
        raise ValueError("Truncated U-Boot kernel payload")
    if len(payload) < 40 or payload[:4] != b"\xd0\x0d\xfe\xed":
        raise ValueError("Expected a recovery FIT")
    if struct.unpack_from(">I", payload, 4)[0] != len(payload):
        raise ValueError("Recovery FIT size mismatch")
    header = bytearray(image[:4096])
    struct.pack_into("<II", header, 16, len(payload), 0x01000000)
    digest = hashlib.sha1()
    for part in (kernel, payload, b""):
        digest.update(part)
        digest.update(struct.pack("<I", len(part)))
    header[576:608] = digest.digest().ljust(32, b"\0")
    result = header + kernel + bytes(-len(kernel) % 4096)
    result += payload + bytes(-len(payload) % 4096)
    if len(result) > 128 * 1024 * 1024:
        raise ValueError("Recovery boot image exceeds the 128 MiB budget")
    Path(output).write_bytes(result)


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit("Usage: bundle-uboot.py <base.img> <recovery.itb> <output.img>")
    try:
        bundle(*sys.argv[1:])
    except (ValueError, OSError) as error:
        sys.exit(str(error))
