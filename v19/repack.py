#!/usr/bin/env python3
"""See build/env/SAGIT_KERNEL_CONTRACT.md sections 1, 2 and 5."""
import hashlib
import json
import struct
import sys
import zlib
from pathlib import Path


def parse(data):
    if data[:8] != b"ANDROID!":
        raise ValueError("Invalid Android boot magic")
    fields = struct.unpack_from("<10I", data, 8)
    k, _, r, _, s, _, _, page, version, _ = fields
    if version != 0 or page not in (2048, 4096, 8192, 16384):
        raise ValueError("Unsupported boot header")
    align = lambda n: (n + page - 1) // page * page
    roff = align(page + k)
    soff = align(roff + r)
    end = align(soff + s)
    if end > len(data) or data[-64:-60] == b"AVBf":
        raise ValueError("Truncated boot or unsupported AVB footer")
    return page, data[page:page+k], data[roff:roff+r], data[soff:soff+s]


def digest_id(parts):
    digest = hashlib.sha1()
    for part in parts:
        digest.update(part)
        digest.update(struct.pack("<I", len(part)))
    return digest.digest().ljust(32, b"\0")


def split_kernel(blob):
    decoder = zlib.decompressobj(31)
    image = decoder.decompress(blob)
    if not decoder.eof or image[56:60] != b"ARM\x64":
        raise ValueError("Invalid ARM64 gzip kernel")
    return image, decoder.unused_data


def main():
    base, kernel_path, output, reference_path = map(Path, sys.argv[1:])
    raw = base.read_bytes()
    page, old_kernel, ramdisk, second = parse(raw)
    reference = reference_path.read_bytes()
    align = lambda n: (n + page - 1) // page * page
    logical_end = page + sum(align(len(p)) for p in (old_kernel, ramdisk, second))
    if len(reference) != logical_end or raw[:logical_end] != reference:
        raise ValueError("Current boot prefix differs from trusted baseline")
    _, dtb = split_kernel(old_kernel)
    image_gz = kernel_path.read_bytes()
    _, extra = split_kernel(image_gz)
    if extra or dtb[:4] != b"\xd0\x0d\xfe\xed":
        raise ValueError("Unexpected kernel suffix or missing DTB")
    kernel = image_gz + dtb
    header = bytearray(raw[:page])
    struct.pack_into("<I", header, 8, len(kernel))
    header[576:608] = digest_id((kernel, ramdisk, second))
    result = bytes(header)
    for part in (kernel, ramdisk, second):
        result += part + b"\0" * (-len(part) % page)
    if len(result) > len(raw):
        raise ValueError("Candidate exceeds current boot partition image")
    new_page, nk, nr, ns = parse(result)
    assert new_page == page and nk == kernel and nr == ramdisk and ns == second
    expected_header = bytearray(raw[:page])
    expected_header[8:12] = result[8:12]
    expected_header[576:608] = result[576:608]
    assert result[:page] == expected_header
    assert split_kernel(nk)[1] == dtb
    assert result[576:608] == digest_id((nk, nr, ns))
    output.write_bytes(result)
    print(json.dumps({
        "boot_bytes": len(result), "page_size": page,
        "base_partition_bytes": len(raw),
        "base_logical_bytes": logical_end,
        "kernel_bytes": len(kernel),
        "ramdisk_sha256": hashlib.sha256(ramdisk).hexdigest(),
        "dtb_sha256": hashlib.sha256(dtb).hexdigest(),
        "candidate_sha256": hashlib.sha256(result).hexdigest(),
        "backup_sha256": hashlib.sha256(raw).hexdigest(),
        "ramdisk_dtb_header_verified": True,
        "boot_id_verified": True,
    }, indent=2))


if __name__ == "__main__":
    main()
