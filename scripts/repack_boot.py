#!/usr/bin/env python3
"""
Repack an Android boot image (header v0) with a new kernel payload.

Usage:
    repack_boot.py <base_boot.img> <new_kernel_image> <out_boot.img>

Keeps everything from the base image (ramdisk, second stage, cmdline,
load addresses, page size, name, os_version, id) and only swaps the
kernel blob.  This lets us keep the ROM's own ramdisk/cmdline while
running a freshly built kernel.

Only header v0 is supported (that is what this device uses:
32-bit ANDROID! header, page_size 4096, kernel = Image.gz-dtb).
"""

import os
import struct
import sys

BOOT_MAGIC = b"ANDROID!"
HDR_V0_SIZE = 1632          # 8+4*7+512+... classic v0 header incl. extra_cmdline
PAGE = 4096


def align(n, page):
    return (n + page - 1) // page * page


def read_image(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] != BOOT_MAGIC:
        raise SystemExit(f"{path}: not an Android boot image (magic={data[:8]!r})")
    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr,
     second_size, second_addr, tags_addr, page_size,
     header_version, os_version) = struct.unpack_from("<10I", data, 8)
    if header_version != 0:
        raise SystemExit(
            f"unsupported header_version={header_version}; this script only handles v0"
        )
    name = data[48:64].split(b"\0")[0]
    cmdline = data[64:576].split(b"\0")[0]
    img_id = data[576:584]

    k_off = page_size
    r_off = align(k_off + kernel_size, page_size)
    s_off = align(r_off + ramdisk_size, page_size)

    kernel = data[k_off:k_off + kernel_size]
    ramdisk = data[r_off:r_off + ramdisk_size]
    second = data[s_off:s_off + second_size] if second_size else b""

    return dict(
        raw=data, kernel=kernel, ramdisk=ramdisk, second=second,
        kernel_addr=kernel_addr, ramdisk_addr=ramdisk_addr,
        second_addr=second_addr, tags_addr=tags_addr,
        page_size=page_size, os_version=os_version, name=name,
        cmdline=cmdline, img_id=img_id,
    )


def build_header(info, kernel_size, ramdisk_size, second_size):
    page = info["page_size"]
    hdr = bytearray(HDR_V0_SIZE)
    hdr[0:8] = BOOT_MAGIC
    struct.pack_into(
        "<10I", hdr, 8,
        kernel_size, info["kernel_addr"],
        ramdisk_size, info["ramdisk_addr"],
        second_size, info["second_addr"],
        info["tags_addr"], page,
        0,                       # header_version
        info["os_version"],
    )
    hdr[48:64] = info["name"].ljust(16, b"\0")[:16]
    hdr[64:576] = info["cmdline"].ljust(512, b"\0")[:512]
    hdr[576:584] = info["img_id"]
    # 584..1632 (extra_cmdline + SEANDROIDENFORCE slot): keep the base image bytes
    hdr[584:HDR_V0_SIZE] = info["raw"][584:HDR_V0_SIZE]
    return bytes(hdr).ljust(page, b"\0")


def main():
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    base, new_kernel, out = sys.argv[1:4]

    info = read_image(base)
    with open(new_kernel, "rb") as f:
        kernel = f.read()

    page = info["page_size"]
    if page not in (2048, 4096, 8192, 16384):
        raise SystemExit(f"unexpected page size {page}")

    ramdisk, second = info["ramdisk"], info["second"]

    header = build_header(info, len(kernel), len(ramdisk), len(second))

    buf = bytearray()
    buf += header
    buf += kernel.ljust(align(len(kernel), page), b"\0")
    buf += ramdisk.ljust(align(len(ramdisk), page), b"\0")
    if second:
        buf += second.ljust(align(len(second), page), b"\0")

    with open(out, "wb") as f:
        f.write(buf)

    print(f"base            : {base}")
    print(f"  page_size     : {page}")
    print(f"  kernel_addr   : 0x{info['kernel_addr']:x}")
    print(f"  ramdisk_addr  : 0x{info['ramdisk_addr']:x}")
    print(f"  tags_addr     : 0x{info['tags_addr']:x}")
    print(f"  cmdline       : {info['cmdline'].decode(errors='replace')}")
    print(f"old kernel size : {len(info['kernel'])}")
    print(f"new kernel size : {len(kernel)}")
    print(f"ramdisk size    : {len(ramdisk)}")
    print(f"wrote           : {out} ({len(buf)} bytes)")


if __name__ == "__main__":
    main()
