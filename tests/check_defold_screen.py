#!/usr/bin/env python3
"""How the game puts its picture on the window (divergence D005, defold/render/screen.fp): the
arcade monitor's scan lines and D020 native text, from top to bottom, when a picture pixel is at least three window
pixels wide, and plain sprite pixels in smaller windows.

One moment of the game is drawn in windows of several sizes and captured (still-diff.py). The
224x288 picture (still-diff.py --set compares that one with reimpl/) goes through the same sums as
the shader, written here on their own, and every pixel of the window must come out the same, give
or take a little rounding.

    python3 tests/check_defold_screen.py        needs tools/defold/build.sh, xvfb-run, import
"""

import importlib.util
import re
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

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
    x, y = np.clip(x, 0, picture.shape[1] - 1), np.clip(y, 0, picture.shape[0] - 1)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - x0)[None, :, None], (y - y0)[:, None, None]
    x1, y1 = np.minimum(x0 + 1, picture.shape[1] - 1), np.minimum(y0 + 1, picture.shape[0] - 1)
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


def score_reference():
    """Compose the two text rows in this round8 frame from the full glyphs."""
    generated = ROOT / "defold/generated"
    table = (generated / "atlas_map.lua").read_text()
    alpha = np.asarray(Image.open(generated / "atlas.png").getchannel("A"), dtype=float) / 255
    def field(name):
        return float(re.search(rf"{name} = ([-.0-9]+)", table).group(1))
    scale = int(field("font_scale"))
    assert scale >= 4
    side = 8 * scale
    score = np.zeros((2 * side, W * scale, 3))
    for row, col, text, rgb in [(0, 9, "HIGH SCORE", (222, 0, 0)), (1, 5, "00     20000", (255, 222, 174))]:
        for i, ch in enumerate(text):
            if ch == " ":
                continue
            x, y = map(int, re.search(rf"\[{ord(ch)}\] = .*?x = (\d+), y = (\d+)", table).groups())
            u = round(x * scale + field("font_u") * alpha.shape[1])
            v = round(y * scale + (1 - scale - field("font_v")) * alpha.shape[0])
            glyph = alpha[v:v + side, u:u + side]
            assert np.any((glyph > 0) & (glyph < 1)), ch
            if ch == "0":
                # A filled bold face with an open counter and clear spacing.
                assert 0.40 < glyph.mean() < 0.55, "score digit weight"
                mid = glyph[side // 2] > 0.5
                assert not mid[side // 2] and not mid[0] and not mid[-1]
                assert np.count_nonzero(np.diff(mid)) == 4, "two solid strokes"
            start = (col + i) * side
            score[row * side:(row + 1) * side, start:start + side] = glyph[:, :, None] * rgb
    return score / 255


def capture(size):
    with tempfile.TemporaryDirectory(prefix="defold-screen-") as tmp:
        shot = still.defold_picture(still.Run(CASE, Path(tmp)), STEP, None, Path(tmp), size)
    return np.asarray(shot, dtype=float) / 255


def main():
    with ThreadPoolExecutor(3) as pool:
        picture, *shots = pool.map(capture, [(W, H)] + [size for size, _ in WINDOWS])
    # The playfield still passes through the monitor shader. The score is drawn last.
    score = score_reference()
    picture[:16] = 0
    failures = 0
    for (size, lines), shot in zip(WINDOWS, shots):
        scale = min(size[0] / W, size[1] / H)
        w, h = int(W * scale + 0.5), int(H * scale + 0.5)
        x, y = (size[0] - w) // 2, (size[1] - h) // 2
        actual = shot[y:y + h, x:x + w]
        target = expected(picture, w, h, lines)
        rows = round(16 * h / H)
        pixel_scale = score.shape[1] / w
        target[:rows] = at(score, (np.arange(w) + 0.5) * pixel_scale - 0.5,
                           (np.arange(rows) + 0.5) * score.shape[0] * H / (16 * h) - 0.5)
        off = np.abs(actual - target).max(axis=2) * 255
        text_error = off[:rows].max()
        off[:rows] = 0
        if not lines:  # a place exactly between two picture pixels may show either one
            for n, size_of, axis in ((w, W, 1), (h, H, 0)):
                between = (2 * np.arange(n) + 1) * size_of % (2 * n) == 0
                off[(slice(None), between) if axis else between] = 0
        around = np.count_nonzero(shot) - np.count_nonzero(shot[y:y + h, x:x + w])
        limit = TOLERANCE if lines else 0
        bad = int((off > limit + 1e-6).sum())
        ok = bad == 0 and around == 0 and text_error <= TOLERANCE
        failures += not ok
        print(f"[{'ok' if ok else 'FAIL'}] window {size[0]}x{size[1]}: {'lines' if lines else 'plain pixels'}, "
              f"score error {text_error:.1f}, {bad} pixels off by more than {limit} (largest {off.max():.1f}), "
              f"{'black' if around == 0 else 'NOT black'} around the picture")
    if failures:
        return 1
    print(f"ok: the picture is on the window as agreed in {len(WINDOWS)} window sizes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
