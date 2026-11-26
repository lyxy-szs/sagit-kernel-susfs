#!/usr/bin/env bash
# 用新内核 + 原厂 boot 的 ramdisk/cmdline/dtb 打包 boot.img（并做完整性校验）
# 用法: BOOT_BACKUP=/path/to/original_boot.img bash scripts/pack.sh <Image.gz|Image.gz-dtb> <out.img>
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BASE="${BOOT_BACKUP:-$HERE/../boot_backup.img}"      # 原厂 boot.img（提供 ramdisk + dtb + cmdline）
SRC="${1:?usage: pack.sh <Image.gz|Image.gz-dtb> <out.img>}"
OUT="${2:?usage: pack.sh <Image.gz|Image.gz-dtb> <out.img>}"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
python3 - "$BASE" "$SRC" "$TMP/Image.gz-dtb" <<'PY'
import struct, sys, zlib
base, src, assembled = sys.argv[1:4]
b = open(base, 'rb').read()
ks = struct.unpack_from('<10I', b, 8)[0]
o = zlib.decompressobj(16 + zlib.MAX_WBITS); o.decompress(b[4096:4096+ks])
old_dtb = o.unused_data           # 原厂 dtb 段（3 个 dtb，顺序原样保留）
data = open(src, 'rb').read()
if data[:2] == b'\x1f\x8b':      # 纯 Image.gz -> 追加原厂 dtb
    open(assembled, 'wb').write(data + old_dtb)
    print(f"拼接 Image.gz({len(data)}) + dtb({len(old_dtb)})")
else:                             # 已是 Image.gz-dtb：校验
    zlib.decompressobj(16 + zlib.MAX_WBITS).decompress(data)
    print("已含 dtb，沿用")
    open(assembled, 'wb').write(data)
PY
python3 "$HERE/repack_boot.py" "$BASE" "$TMP/Image.gz-dtb" "$OUT"
echo "完成: $OUT"
