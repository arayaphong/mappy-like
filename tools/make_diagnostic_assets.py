#!/usr/bin/env python3
"""Build original tile, palette and tone fixtures for the native board diagnostic."""

import argparse
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    tiles = bytearray([0xff] * 4096)
    tiles[16:32] = bytes(16)  # Tile 1 uses pen 3.
    tiles[32:48] = bytes([0xf0] * 16)  # Tile 2 uses pen 1.
    palette = bytearray(32)
    palette[17] = 0xc7
    palette[31] = 0x3f
    tile_lookup = bytearray(256)
    tile_lookup[1] = 1
    tile_lookup[3] = 15
    triangle = bytes(range(16)) + bytes(reversed(range(16)))

    args.output.write_bytes(
        b"MPYASSET\x01" + tiles + bytes(16384) + palette + tile_lookup + bytes(256)
        + triangle * 8
    )


if __name__ == "__main__":
    main()
