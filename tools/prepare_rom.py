#!/usr/bin/env python3
"""Prepare a local build from the user's existing Mappy (US) archive."""

import argparse
from pathlib import Path
from zipfile import BadZipFile, ZipFile
from zlib import crc32

MAIN = (
    ("mpx_3.1d", 0x2000, 0x52E6C708),
    ("mp1_2.1c", 0x2000, 0xA958A61C),
    ("mpx_1.1b", 0x2000, 0x203766D4),
)
SUB = (("mp1_4.1k", 0x2000, 0x8182DD5B),)
ASSETS = (
    ("mp1_5.3b", 0x1000, 0x16498B9F),
    ("mp1_6.3m", 0x2000, 0xF2D9647A),
    ("mp1_7.3n", 0x2000, 0x757CF2B6),
    ("mp1-5.5b", 0x20, 0x56531268),
    ("mp1-6.4c", 0x100, 0x50765082),
    ("mp1-7.5k", 0x100, 0x5396BD78),
    ("mp1-3.3m", 0x100, 0x16A9166A),
)
MAGIC = b"MPYASSET\x01"


def verified_member(archive, spec):
    name, expected_size, expected_crc = spec
    info = archive.getinfo(name)
    if info.file_size != expected_size or info.CRC != expected_crc:
        raise ValueError(f"{name} does not match the expected Mappy (US) ROM set")
    data = archive.read(info)
    if crc32(data) != expected_crc:
        raise ValueError(f"checksum failed for {name}")
    return data


def array_declaration(symbol, data):
    rows = ["    " + ", ".join(f"0x{byte:02x}" for byte in data[i:i + 16]) + ","
            for i in range(0, len(data), 16)]
    return f"inline constexpr std::array<std::uint8_t, {len(data)}> {symbol}{{\n" + "\n".join(rows) + "\n};\n"


def write_if_changed(path, data):
    if path.exists() and path.read_bytes() == data:
        return
    staged = path.with_suffix(path.suffix + ".tmp")
    staged.write_bytes(data)
    staged.replace(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("build_dir", type=Path)
    args = parser.parse_args()
    try:
        with ZipFile(args.archive) as source:
            main_code = b"".join(verified_member(source, spec) for spec in MAIN)
            sub_code = b"".join(verified_member(source, spec) for spec in SUB)
            chars, even, odd, palette, tiles, sprites, waveforms = (
                verified_member(source, spec) for spec in ASSETS
            )
    except (OSError, KeyError, BadZipFile, ValueError) as exc:
        parser.exit(1, f"Could not prepare {args.archive}: {exc}\n")

    sprite_data = bytearray(len(even) + len(odd))
    sprite_data[::2] = even
    sprite_data[1::2] = odd
    header = ("#pragma once\n#include <array>\n#include <cstdint>\n"
              "namespace mappy::program {\n"
              + array_declaration("main", main_code)
              + array_declaration("sound", sub_code)
              + "}\n")
    args.build_dir.mkdir(parents=True, exist_ok=True)
    write_if_changed(args.build_dir / "rom_program.hpp", header.encode())
    write_if_changed(args.build_dir / "mappy.assets",
                     MAGIC + chars + sprite_data + palette + tiles + sprites + waveforms)


if __name__ == "__main__":
    main()
