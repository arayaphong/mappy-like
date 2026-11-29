#!/usr/bin/env python3
"""Read --trace-vblank-ram from stdin and write one SHA-256 record per VBlank."""

import hashlib
import sys

from vblank_ram import read_vblank_ram


def main():
    frame = 0
    while sample := read_vblank_ram(sys.stdin.buffer, frame):
        tick, ram = sample
        digest = hashlib.sha256(ram).hexdigest()
        sys.stdout.buffer.write(f"{frame} {tick} {len(ram)} {digest}\n".encode("ascii"))
        frame += 1


if __name__ == "__main__":
    try:
        main()
    except ValueError as error:
        raise SystemExit(str(error))
