#!/usr/bin/env python3
"""把 ipa 里所有 Mach-O 的最低系统版本改低，让 dyld 肯加载。

背景：Andarium 的 5 个 framework 都写着 minos 26.0，设备是 18.3.2，dyld 直接拒绝
映射。这里只改两样东西——每个 Mach-O 的 LC_BUILD_VERSION.minos，和主程序
Info.plist 的 MinimumOSVersion。代码一个字节都不动，所以能不能跑取决于它到底有
没有用到 26 才有的 API：真用了，会在启动时以符号缺失/未识别选择器的方式崩，崩溃
日志会指出是哪个符号。

用法：
    python3 patch_minos.py Andarium-1.2-19.ipa --target 18.0
    # 产物：Andarium-1.2-19-ios18.ipa
"""

from __future__ import annotations

import argparse
import os
import plistlib
import shutil
import struct
import sys
import tempfile
import zipfile

MH_MAGIC_64 = 0xFEEDFACF
MH_MAGIC = 0xFEEDFACE
FAT_MAGIC = 0xCAFEBABE
FAT_MAGIC_64 = 0xCAFEBABF

LC_VERSION_MIN_IPHONEOS = 0x25
LC_BUILD_VERSION = 0x32
LC_CODE_SIGNATURE = 0x1D

PLATFORM_IOS = 2


def encode_version(text: str) -> int:
    parts = (text.split(".") + ["0", "0"])[:3]
    major, minor, patch = (int(p) for p in parts)
    return (major << 16) | (minor << 8) | patch


def decode_version(value: int) -> str:
    return f"{value >> 16}.{(value >> 8) & 0xFF}.{value & 0xFF}"


def patch_thin(data: bytearray, target: int, label: str, report: list[str]) -> bool:
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic != MH_MAGIC_64:
        report.append(f"  跳过 {label}：不是 64 位 Mach-O（magic=0x{magic:08X}）")
        return False

    ncmds = struct.unpack_from("<I", data, 16)[0]
    offset = 32  # mach_header_64
    changed = False
    for _ in range(ncmds):
        if offset + 8 > len(data):
            break
        cmd, cmdsize = struct.unpack_from("<II", data, offset)
        if cmdsize < 8 or offset + cmdsize > len(data):
            break
        if cmd == LC_BUILD_VERSION:
            platform, minos, sdk = struct.unpack_from("<III", data, offset + 8)
            if platform == PLATFORM_IOS and minos > target:
                struct.pack_into("<I", data, offset + 12, target)
                report.append(f"  {label}: LC_BUILD_VERSION {decode_version(minos)} → {decode_version(target)}")
                changed = True
        elif cmd == LC_VERSION_MIN_IPHONEOS:
            version, sdk = struct.unpack_from("<II", data, offset + 8)
            if version > target:
                struct.pack_into("<I", data, offset + 8, target)
                report.append(f"  {label}: LC_VERSION_MIN_IPHONEOS {decode_version(version)} → {decode_version(target)}")
                changed = True
        offset += cmdsize
    if not changed:
        report.append(f"  {label}: 无需修改")
    return changed


def patch_file(path: str, target: int, report: list[str]) -> bool:
    with open(path, "rb") as handle:
        data = bytearray(handle.read())
    if len(data) < 32:
        return False
    magic = struct.unpack_from(">I", data, 0)[0]
    changed = False
    if magic in (FAT_MAGIC, FAT_MAGIC_64):
        # 胖二进制：逐个切片处理。这里只可能遇到 arm64，仍按通用方式遍历。
        count = struct.unpack_from(">I", data, 4)[0]
        wide = magic == FAT_MAGIC_64
        entry = 32 if wide else 20
        for index in range(count):
            base = 8 + index * entry
            if wide:
                _, _, offset, size, _, _ = struct.unpack_from(">iiQQII", data, base)
            else:
                _, _, offset, size, _ = struct.unpack_from(">iiIII", data, base)
            slice_data = data[offset:offset + size]
            if patch_thin(bytearray(slice_data), target, f"{os.path.basename(path)}[slice {index}]", report):
                data[offset:offset + size] = slice_data
                changed = True
    else:
        changed = patch_thin(data, target, os.path.basename(path), report)
    if changed:
        with open(path, "wb") as handle:
            handle.write(data)
    return changed


def is_macho(path: str) -> bool:
    try:
        with open(path, "rb") as handle:
            head = handle.read(4)
    except OSError:
        return False
    if len(head) < 4:
        return False
    magic_le = struct.unpack("<I", head)[0]
    magic_be = struct.unpack(">I", head)[0]
    return magic_le in (MH_MAGIC_64, MH_MAGIC) or magic_be in (FAT_MAGIC, FAT_MAGIC_64)


def walk_machos(root: str) -> list[str]:
    found: list[str] = []
    for directory, _, files in os.walk(root):
        for name in files:
            full = os.path.join(directory, name)
            if os.path.islink(full):
                continue
            if is_macho(full):
                found.append(full)
    return sorted(found)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("ipa")
    parser.add_argument("--target", default="18.0", help="目标最低系统版本，例如 18.0")
    parser.add_argument("--out", default=None)
    args = parser.parse_args()

    target = encode_version(args.target)
    out = args.out or args.ipa.replace(".ipa", f"-ios{args.target.split('.')[0]}.ipa")

    work = tempfile.mkdtemp(prefix="minospatch-")
    try:
        with zipfile.ZipFile(args.ipa) as archive:
            archive.extractall(work)

        payload = os.path.join(work, "Payload")
        apps = [d for d in os.listdir(payload) if d.endswith(".app")]
        if not apps:
            print("没找到 Payload/*.app", file=sys.stderr)
            return 1
        app = os.path.join(payload, apps[0])

        report: list[str] = []
        machos = walk_machos(app)
        print(f"扫描 {len(machos)} 个 Mach-O：")
        patched = 0
        for path in machos:
            if patch_file(path, target, report):
                patched += 1
        print("\n".join(report))
        print(f"改了 {patched} 个文件")

        info = os.path.join(app, "Info.plist")
        with open(info, "rb") as handle:
            plist = plistlib.load(handle)
        old = plist.get("MinimumOSVersion")
        plist["MinimumOSVersion"] = args.target
        with open(info, "wb") as handle:
            plistlib.dump(plist, handle)
        print(f"Info.plist MinimumOSVersion: {old} → {args.target}")

        # 签名在改字节后已失效，删掉，让侧载工具整体重签
        removed = 0
        for directory, dirs, _ in os.walk(app):
            for name in list(dirs):
                if name == "_CodeSignature":
                    shutil.rmtree(os.path.join(directory, name))
                    dirs.remove(name)
                    removed += 1
        print(f"删除 _CodeSignature 目录 {removed} 个")

        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=1) as archive:
            for directory, _, files in os.walk(work):
                for name in files:
                    full = os.path.join(directory, name)
                    archive.write(full, os.path.relpath(full, work))

        print(f"输出：{out}（{os.path.getsize(out) / 1048576:.0f} MB）")
        print("用 AltStore / SideStore 侧载它，崩溃时把控制台日志里第一个未找到的符号发我。")
        return 0
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
