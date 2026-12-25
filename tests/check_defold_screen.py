#!/usr/bin/env python3
"""How the game puts its picture on the window (divergence D005, defold/render/screen.fp): the
arcade monitor's scan lines, from top to bottom, when a picture pixel is at least three window
pixels wide, and plain pixels in smaller windows.

Gameplay and pause text share the same filter. Capture each with still-diff.py. The
224x288 picture (still-diff.py --set checks its RGB digest) goes through the same sums as
the shader, written here on their own, and every pixel of the window must come out the same, give
or take a little rounding.

    python3 tests/check_defold_screen.py        needs tools/defold/build.sh, xvfb-run, import
"""

import importlib.util
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("still_diff", ROOT / "tools" / "defold" / "still-diff.py")
still = importlib.util.module_from_spec(spec)
spec.loader.exec_module(still)

W, H = 224, 288
CASE, STEP = "round8", 2360
# Window sizes and whether the lines show: a phone, exactly three, wider than the picture, small.
WINDOWS = [((1080, 1389), True), ((672, 864), True), ((1000, 900), True), ((600, 760), False), ((448, 576), False)]
TOLERANCE = 4  # of 255
DEPTH, GAIN = 0.75, 1.4


def at(picture, x, y):
    """The picture between its pixels, x and y counted from the centre of pixel 0."""
    x, y = np.clip(x, 0, W - 1), np.clip(y, 0, H - 1)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - x0)[None, :, None], (y - y0)[:, None, None]
    x1, y1 = np.minimum(x0 + 1, W - 1), np.minimum(y0 + 1, H - 1)
    top = picture[y0][:, x0] * (1 - fx) + picture[y0][:, x1] * fx
    low = picture[y1][:, x0] * (1 - fx) + picture[y1][:, x1] * fx
    return top * (1 - fy) + low * fy


def expected(picture, w, h, lines):
    x, y = (np.arange(w) + 0.5) * W / w, (np.arange(h) + 0.5) * H / h
    if not lines:
        return picture[np.floor(y).astype(int)][:, np.floor(x).astype(int)]
    sharp, soft = [], []
    for place, scale in ((x, w / W), (y, h / H)):
        left = np.floor(place - 0.5)
        part = place - 0.5 - left
        sharp.append(left + np.clip((part - 0.5) * scale + 0.5, 0, 1))
        soft.append(left + part * part * (3 - 2 * part))
    color = (at(picture, *sharp) + at(picture, *soft)) / 2
    wave = np.sinc(W / w) * np.cos(2 * np.pi * x)
    line = 1 - DEPTH * (0.5 + 0.5 * wave)
    return np.minimum(color ** 2.2 * line[None, :, None] * GAIN, 1) ** (1 / 2.2)


def capture(size, case=CASE, step=STEP, pause=None):
    with tempfile.TemporaryDirectory(prefix="defold-screen-") as tmp:
        shot = still.defold_picture(still.Run(case, Path(tmp)), step, pause, Path(tmp), size)
    return np.asarray(shot, dtype=float) / 255


def check_sign_text():
    # During each overlap compare the entire line (including spaces, letter
    # counters and two pixels of padding) with the same line on plain black.
    # Each row lists the step, left and top in pixels, and width in cells.
    samples = [
        (801, 89, 112, 5), (820, 49, 128, 15),     # MAPPY, AS MICRO POLICE
        (889, 97, 176, 4), (972, 33, 192, 19),     # GORO, AS BOSS THE BIG BIT
        (1041, 89, 240, 6), (1125, 49, 256, 16),   # MEOWKY, AS NAUGHTY FOLKS
        (1277, 81, 24, 8),                         # STARRING on the return
    ]
    with ThreadPoolExecutor(3) as pool:
        clear, *overlaps = pool.map(lambda step: capture((W, H), None, step),
                                    [1210] + [row[0] for row in samples])
    failures = 0
    for (step, x, y, cells), frame in zip(samples, overlaps):
        region = np.s_[y-2:y+10, x-2:x+8*cells+2]
        if not clear[region].any() or not np.array_equal(frame[region], clear[region]):
            print(f"[FAIL] sign interferes with lettering at step {step}")
            failures += 1
    if not failures:
        print(f"[ok] {len(samples)} cast lines match the unobscured text including padding")
    return failures


def main():
    with ThreadPoolExecutor(3) as pool:
        picture, *shots = pool.map(capture, [(W, H)] + [size for size, _ in WINDOWS])
    # Include the score rows in the same pixel comparison as the playfield.
    assert picture[:16].any(), "missing score text in the game framebuffer"
    failures = 0
    for (size, lines), shot in zip(WINDOWS, shots):
        scale = min(size[0] / W, size[1] / H)
        w, h = int(W * scale + 0.5), int(H * scale + 0.5)
        x, y = (size[0] - w) // 2, (size[1] - h) // 2
        off = np.abs(shot[y:y + h, x:x + w] - expected(picture, w, h, lines)).max(axis=2) * 255
        if not lines:  # a place exactly between two picture pixels may show either one
            for n, size_of, axis in ((w, W, 1), (h, H, 0)):
                between = (2 * np.arange(n) + 1) * size_of % (2 * n) == 0
                off[(slice(None), between) if axis else between] = 0
        around = np.count_nonzero(shot) - np.count_nonzero(shot[y:y + h, x:x + w])
        limit = TOLERANCE if lines else 0
        bad = int((off > limit + 1e-6).sum())
        ok = bad == 0 and around == 0
        failures += not ok
        print(f"[{'ok' if ok else 'FAIL'}] window {size[0]}x{size[1]}: {'lines' if lines else 'plain pixels'}, "
              f"{bad} pixels off by more than {limit} (largest {off.max():.1f}), "
              f"{'black' if around == 0 else 'NOT black'} around the picture")
    # Pause text uses the overlay mesh, which must also be drawn before scaling.
    pause = capture((W, H), None, 1500, 0)
    enlarged = capture((3 * W, 3 * H), None, 1500, 0)
    error = np.abs(enlarged - expected(pause, 3 * W, 3 * H, True)).max() * 255
    if error > TOLERANCE:
        print(f"[FAIL] pause overlay at 3x: largest error {error:.1f}")
        failures += 1
    failures += check_sign_text()
    if failures:
        return 1
    print(f"ok: the picture is on the window as agreed in {len(WINDOWS)} window sizes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
