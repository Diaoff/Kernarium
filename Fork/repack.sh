#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# 把「软件光栅化」的运行时塞进 fork 编出来的 app，产出一份能在 iOS 18 上启动的 ipa。
#
# 官方包里嵌的 KRuntime 是按 KosmicKrisp（Metal 4）编的，18.3.2 上 dyld 直接拒载；
# 这里用 -DUML_APPLE_GPU_SOFTWARE=ON、floor=18 重编的那一份替换掉，同时换掉 Mesa，
# 删掉 KosmicKrisp，并把剩下所有 Mach-O（主程序、AOT 框架）的 minos 降到 18。
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP=${1:-"$ROOT/.build/dd/Build/Products/Release-iphoneos/Andarium.app"}
OUT=${2:-"$ROOT/Andarium-soft.ipa"}

SOFTWARE_PREFIX="$ROOT/.build/dependencies/apple-gpu-vulkan-experiment/ios-device-software-arm64"
RUNTIME_FRAMEWORK="$ROOT/.build/kernarium-runtime-ios-device-android-4k/Kernarium/Runtime/KRuntime_Android_6_18_4K.framework"

fail() { printf '%s\n' "Fork/repack.sh: $*" >&2; exit 1; }

[ -d "$APP" ] || fail "missing app bundle: $APP"
[ -d "$RUNTIME_FRAMEWORK" ] || fail "missing software runtime: $RUNTIME_FRAMEWORK"
[ -d "$SOFTWARE_PREFIX/Frameworks/MesaGallium.framework" ] || fail "missing software Mesa"

STAGE=$(mktemp -d "${TMPDIR:-/tmp}/andarium-repack.XXXXXX")
trap 'rm -rf -- "$STAGE"' EXIT HUP INT TERM
mkdir -p "$STAGE/Payload"
cp -R "$APP" "$STAGE/Payload/"
BUNDLE="$STAGE/Payload/$(basename "$APP")"
FRAMEWORKS="$BUNDLE/Frameworks"

rm -rf "$FRAMEWORKS/KRuntime_Android_6_18_4K.framework" \
       "$FRAMEWORKS/KosmicKrisp.framework" \
       "$FRAMEWORKS/MesaGallium.framework" \
       "$FRAMEWORKS/MesaEGL.framework"
cp -R "$RUNTIME_FRAMEWORK" "$FRAMEWORKS/"
cp -R "$SOFTWARE_PREFIX/Frameworks/MesaGallium.framework" \
      "$SOFTWARE_PREFIX/Frameworks/MesaEGL.framework" "$FRAMEWORKS/"

# 重编的运行时是未签名的，替换进去的框架也一样：整个包由侧载工具重新签名。
find "$STAGE/Payload" -name _CodeSignature -type d -prune -exec rm -rf {} +

( cd "$STAGE" && zip -qry "$OUT" Payload )

# 剩下的二进制（主程序、UmlArm64Aot）还是 minos 26，统一降到 18。
python3 -B "$ROOT/Fork/patch_minos.py" "$OUT" --target 18.0 --out "${OUT%.ipa}-ios18.ipa"
rm -f "$OUT"
ls -lh "${OUT%.ipa}-ios18.ipa"
