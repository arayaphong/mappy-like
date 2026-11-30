#!/usr/bin/env python3
"""Compare VBlank RAM from two Native cold boots."""

import argparse
import subprocess
import sys
from pathlib import Path

from vblank_ram import RAM_SIZE, VIDEO_RAM_SIZE, read_vblank_ram


def compare(left, right, frames, flip_byte):
    for frame in range(frames):
        left_sample = read_vblank_ram(left, frame)
        right_sample = read_vblank_ram(right, frame)
        if left_sample is None or right_sample is None:
            raise ValueError(f"Missing VBlank RAM record at frame {frame}")
        tick, left_ram = left_sample
        right_tick, right_ram = right_sample
        if tick != right_tick:
            print(f"Frame {frame} VBlank tick mismatch: left={tick}, right={right_tick}",
                  file=sys.stderr)
            return False

        if flip_byte is not None and frame == flip_byte[0]:
            address = flip_byte[1]
            right_ram = bytearray(right_ram)
            right_ram[address] ^= 1

        if left_ram != right_ram:
            address = next(i for i, (a, b) in enumerate(zip(left_ram, right_ram)) if a != b)
            region = "Video RAM" if address < VIDEO_RAM_SIZE else "Work RAM"
            print(f"Frame {frame} tick {tick} {region} at 0x{address:04X}: "
                  f"left=0x{left_ram[address]:02X}, right=0x{right_ram[address]:02X}",
                  file=sys.stderr)
            return False

    if left.read(1) or right.read(1):
        raise ValueError(f"Unexpected VBlank RAM data after frame {frames - 1}")
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--frames", type=int, default=1200)
    parser.add_argument("--assets", type=Path)
    parser.add_argument("--left-replay", type=Path, help="play this input file on the left")
    parser.add_argument("--right-replay", type=Path, help="play this input file on the right")
    parser.add_argument("--flip-byte", nargs=2, metavar=("FRAME", "ADDRESS"),
                        type=lambda text: int(text, 0),
                        help="flip bit 0 in a right-hand RAM copy for a detection test")
    args = parser.parse_args()
    if not 1 <= args.frames <= 1_000_000:
        parser.error("--frames must be between 1 and 1000000")
    if args.flip_byte is not None:
        frame, address = args.flip_byte
        if not 0 <= frame < args.frames or not 0 <= address < RAM_SIZE:
            parser.error("--flip-byte requires a zero-based frame and an address 0x0000–0x27FF")

    player = Path(__file__).resolve().parents[1] / "build" / "mappy"
    command = [str(player), "--headless", str(args.frames), "--trace-vblank-ram"]
    if args.assets is not None:
        command.extend(("--assets", str(args.assets)))
    left_command, right_command = command.copy(), command.copy()
    if args.left_replay is not None:
        left_command.extend(("--replay", str(args.left_replay)))
    if args.right_replay is not None:
        right_command.extend(("--replay", str(args.right_replay)))

    try:
        with subprocess.Popen(left_command, stdout=subprocess.PIPE) as left:
            with subprocess.Popen(right_command, stdout=subprocess.PIPE) as right:
                if not compare(left.stdout, right.stdout, args.frames, args.flip_byte):
                    return 1
                left_status, right_status = left.wait(), right.wait()
                if left_status or right_status:
                    raise ValueError(f"Native process failed: left={left_status}, right={right_status}")
    except (OSError, ValueError) as error:
        parser.exit(2, f"{error}\n")

    print(f"Matched {args.frames} VBlanks ({RAM_SIZE} RAM bytes per frame).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
