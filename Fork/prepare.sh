#!/bin/bash
# 取官方发布包里的运行时五件套与 Android 系统镜像，摆到上游工程期望的位置，
# 再把最低系统版本降到 18.0（设备是 iOS 18.3.2），最后生成工程。
#
#   bash Fork/prepare.sh [--no-project]
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
IPA_URL="https://github.com/imxieyi/Kernarium/releases/download/andarium-1.2/Andarium-1.2-19.ipa"
CACHE="$ROOT/.build/Andarium-1.2-19.ipa"

mkdir -p .build Fork/Frameworks

if [ ! -f "$CACHE" ]; then
  echo "== 下载官方包"
  curl -sS -L --no-progress-meter --retry 3 -o "$CACHE.part" "$IPA_URL"
  mv "$CACHE.part" "$CACHE"
fi
echo "== 包：$(du -h "$CACHE" | cut -f1)"

echo "== 解压框架与系统镜像"
rm -rf .build/andarium-system Fork/Frameworks
unzip -q -o "$CACHE" \
  'Payload/Andarium.app/Frameworks/*' \
  'Payload/Andarium.app/andarium-system/*' \
  -d .build/unpack
mv .build/unpack/Payload/Andarium.app/Frameworks Fork/Frameworks
mv .build/unpack/Payload/Andarium.app/andarium-system .build/
rm -rf .build/unpack

echo "== 降最低系统版本到 18.0"
python3 - <<'PY'
import os, struct, sys
TARGET = (18 << 16)
def patch(path):
    data = bytearray(open(path, "rb").read())
    if struct.unpack_from("<I", data, 0)[0] != 0xFEEDFACF:
        return False
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off, changed = 32, False
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, off)
        if cmd == 0x32:                      # LC_BUILD_VERSION
            platform, minos, sdk = struct.unpack_from("<III", data, off + 8)
            if platform == 2 and minos > TARGET:
                struct.pack_into("<I", data, off + 12, TARGET)
                changed = True
        off += size
    if changed:
        open(path, "wb").write(data)
    return changed
count = 0
for root, _, files in os.walk("Fork/Frameworks"):
    for name in files:
        path = os.path.join(root, name)
        if not os.path.islink(path) and patch(path):
            count += 1
            print("  ", path)
print(f"   共 {count} 个")
PY

echo "== 目录"
du -sh Fork/Frameworks/* .build/andarium-system

if [ "${1:-}" != "--no-project" ]; then
  echo "== 生成工程"
  xcodegen generate --spec Fork/project.yml --project Fork
fi
