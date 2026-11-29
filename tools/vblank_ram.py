"""Binary records written by mappy --trace-vblank-ram."""

import struct

TICK = struct.Struct("<Q")
VIDEO_RAM_SIZE = 0x1000
RAM_SIZE = VIDEO_RAM_SIZE + 0x1800
RECORD_SIZE = TICK.size + RAM_SIZE


def read_vblank_ram(source, frame):
    record = source.read(RECORD_SIZE)
    if not record:
        return None
    if len(record) != RECORD_SIZE:
        raise ValueError(f"Incomplete VBlank RAM record at frame {frame}")
    (tick,) = TICK.unpack_from(record)
    return tick, record[TICK.size:]
