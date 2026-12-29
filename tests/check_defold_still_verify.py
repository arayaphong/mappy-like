"""Check the picture verifier with drawn pictures, and its lock files. Needs no game or display."""
import importlib.util
from pathlib import Path
import sys

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools/defold"))
import locks  # noqa: E402

spec = importlib.util.spec_from_file_location("still_diff", ROOT / "tools/defold/still-diff.py")
still = importlib.util.module_from_spec(spec)
spec.loader.exec_module(still)


def main():
    # Every level of each channel, so both grids meet all their boundaries.
    base = Image.new("RGB", (256, 4))
    base.putdata([(x, 255 - x, (x * 7 + y) % 256) for y in range(4) for x in range(256)])
    full = still.picture_digest(base)
    lock = (full, *still.reduced_digests(base))
    assert still.picture_digest(base) == full, "the check changed the picture"
    assert still.verify_picture(base, full, lock) == "exact"

    def changed(x, channel, amount):
        picture = base.copy()
        colour = list(picture.getpixel((x, 1)))
        colour[channel] += amount
        if not 0 <= colour[channel] <= 255:
            return None
        picture.putpixel((x, 1), tuple(colour))
        return still.verify_picture(picture, full, lock)

    for x in range(256):
        for channel in range(3):
            for sign in (-1, 1):
                level = base.getpixel((x, 1))[channel] + sign
                assert changed(x, channel, sign) == ("reduced" if 0 <= level <= 255 else None), (x, channel, sign)
                assert changed(x, channel, 8 * sign) is None, (x, channel, sign)
    near = base.copy()
    near.putpixel((9, 1), tuple(v ^ 1 for v in base.getpixel((9, 1))))
    assert still.verify_picture(near, full, None) is None
    assert still.verify_picture(near, full, ("0" * 64, *lock[1:])) is None, "stale reduced lock accepted"
    assert still.verify_picture(near, None, lock) is None
    # Moving everything by a pixel must fail.
    assert still.verify_picture(base.transform(base.size, Image.Transform.AFFINE, (1, 0, 1, 0, 1, 0)), full, lock) is None

    exact, reduced = locks.read_still_locks(), locks.read_reduced_locks()
    assert exact.keys() == reduced.keys(), "the two lock files list different pictures"
    assert all(reduced[label][0] == digest for label, digest in exact.items()), "stale reduced locks"
    print(f"ok: one-level rounding passes, larger or moved colours fail, {len(exact)} pictures have both locks")


if __name__ == "__main__":
    main()
