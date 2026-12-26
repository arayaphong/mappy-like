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
    ph, pw = picture.shape[:2]
    x, y = np.clip(x, 0, pw - 1), np.clip(y, 0, ph - 1)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - x0)[None, :, None], (y - y0)[:, None, None]
    x1, y1 = np.minimum(x0 + 1, pw - 1), np.minimum(y0 + 1, ph - 1)
    top = picture[y0][:, x0] * (1 - fx) + picture[y0][:, x1] * fx
    low = picture[y1][:, x0] * (1 - fx) + picture[y1][:, x1] * fx
    return top * (1 - fy) + low * fy


def expected(picture, w, h, lines):
    ph, pw = picture.shape[:2]
    x, y = (np.arange(w) + 0.5) * pw / w, (np.arange(h) + 0.5) * ph / h
    if not lines:
        if pw > W:
            return at(picture, x - 0.5, y - 0.5)
        return picture[np.floor(y).astype(int)][:, np.floor(x).astype(int)]
    sharp, soft = [], []
    for place, scale in ((x, w / pw), (y, h / ph)):
        left = np.floor(place - 0.5)
        part = place - 0.5 - left
        sharp.append(left + np.clip((part - 0.5) * scale + 0.5, 0, 1))
        soft.append(left + part * part * (3 - 2 * part))
    color = (at(picture, *sharp) + at(picture, *soft)) / 2
    # The monitor keeps one period per logical column at either render density.
    wave = np.sinc(W / w) * np.cos(2 * np.pi * x * (W / pw))
    line = 1 - DEPTH * (0.5 + 0.5 * wave)
    return np.minimum(color ** 2.2 * line[None, :, None] * GAIN, 1) ** (1 / 2.2)


def capture(size, case=CASE, step=STEP, pause=None, *, unfiltered=False, fraction=1.0):
    with tempfile.TemporaryDirectory(prefix="defold-screen-") as tmp:
        shot = still.defold_picture(still.Run(case, Path(tmp)), step, pause, Path(tmp), size,
                                    unfiltered=unfiltered, fraction=fraction)
    return np.asarray(shot, dtype=float) / 255


def check_mappy_hold():
    # D041: on the last step of M06, a cursor of exactly 1 used to restore
    # the bind pose. Compare just the player, as the lives counter changes.
    def player(step):
        return capture((W, H), "round8", step)[240:256, 151:167]

    resting = player(1880)
    if not np.array_equal(resting, player(1947)) or np.array_equal(resting, player(1948)):
        print("[FAIL] M06 must hold the fainted pose until Mappy disappears")
        return 1
    print("[ok] M06 holds through the last visible step before respawn")
    return 0


def check_goro_hold():
    # D046: G03 starts at 1780 and freezes exactly eight cycles later.
    # Include the space above Goro where the bind pose exposed the placard.
    def goro(step, y):
        return capture((W, H), "game-over", step)[y-8:y+16, 190:213]

    floating = goro(1780, 82)
    assert floating[8:].any() and not floating[:8].any()
    for step in (1908, 2010):
        if not np.array_equal(floating, goro(step, 142)):
            print(f"[FAIL] Goro must hold G03 without a sign during M06 at step {step}")
            return 1
    print("[ok] G03 holds without a sign from capture until Goro disappears")
    return 0


def check_meowky_walk(scale=1):
    # D053: two cats walk in opposite directions, one tick out of phase.
    # These four pairs span all eight phases, including both handovers.
    size = (W * scale, H * scale)
    y = 192 * scale
    planted = {}
    for step in (1862, 1864, 1866, 1868):
        picture = capture(size, "wave-clear", step, unfiltered=True)
        for x in (136, 190):
            span = slice(x * scale, (x + 14) * scale)
            sole = picture[y-1, span]
            floor = picture[y, span]
            if not sole.any() or not floor[0].any() or not np.all(floor == floor[0]):
                print(f"[FAIL] MK01 floor contact at step {step}, x={x} ({scale}x)")
                return 1
            if scale == 4:
                # D054: the camera stays still. Compare the same paw at
                # touchdown and mid-stance. The rightward cat puts both paws
                # down on the first frame of each pair, leading with the rightmost.
                pixels = np.flatnonzero(sole.any(axis=1))
                contact = np.split(pixels, np.flatnonzero(np.diff(pixels) > 1) + 1)[-1]
                if step in (1862, 1866):
                    planted[x] = contact.mean()
                elif abs(contact.mean() - planted[x]) > 0.5:
                    print(f"[FAIL] MK01 planted paw slid at step {step}, x={x} ({scale}x)")
                    return 1
    print("[ok] MK01 paws meet the floor through a full stride in both directions")
    return 0


def check_meowky_blink(scale=1):
    # The middle cat is alone on this stretch of floor. Check the raw render
    # so the monitor's scanlines cannot hide a missed floor contact at 4x.
    size = (W * scale, H * scale)
    for step, visible in ((1905, True), (1906, False), (1910, True)):
        picture = capture(size, "wave-clear", step, unfiltered=True)
        body = picture[144*scale:160*scale, 167*scale:183*scale]
        if visible:
            # D051: the tail, back and head each meet the same floor line.
            floor = body[-1]
            contacts = (floor[a*scale:b*scale].any() for a, b in ((0, 3), (4, 7), (10, 14)))
            # At full scale the top ear reaches the ninth row from the floor.
            if not all(contacts) or body[:7*scale].any() or not body[7*scale:8*scale].any():
                print(f"[FAIL] MK04 must lie flat on the floor at step {step} ({scale}x)")
                return 1
        elif body.any():
            print(f"[FAIL] MK04 still visible during blink at step {step}")
            return 1
    print("[ok] MK04 rests on the floor, blinks and returns")
    return 0


def check_neon():
    title = capture((W, H), None, 600)
    # A blue falloff above and below the yellow P. The outer samples catch
    # both a missing blur and accidental double multiplication by alpha.
    for rows in ([68, 66, 64], [114, 117, 118]):
        halo = title[rows, 107] * 255
        blue = halo[:, 2]
        if not (blue[0] > blue[1] > blue[2] > 12 and (blue > 2 * halo[:, 1]).all()):
            print(f"[FAIL] neon halo at rows {rows}: {halo}")
            return 1
    enlarged = capture((3 * W, 3 * H), None, 600)
    error = np.abs(enlarged - expected(title, 3 * W, 3 * H, True)).max() * 255
    if error > TOLERANCE:
        print(f"[FAIL] neon at 3x: largest error {error:.1f}")
        return 1
    print("[ok] blue neon falloff and title scanlines at 3x")
    return 0


def check_sign_curtain():
    # Original curtain top at each hold, plus two mid-slide samples: the
    # character and name are still covered at 801, partially exposed at 817.
    edges = {792: 64, 801: 82, 817: 114, 820: 120, 889: 138,
             972: 184, 1041: 202, 1125: 250, 1201: 282}
    returning = [1277, 1296]  # back through the top and at rest above the cast
    steps = list(edges) + returning
    with ThreadPoolExecutor(3) as pool:
        clear, *shots = pool.map(lambda step: capture((W, H), None, step), [1210] + steps)
    # Step 1210 shows all characters and both lines per character on black.
    ink = clear.any(axis=2)
    assert all(ink[row:row+8].any() for row in (24, 112, 128, 176, 192, 240, 256))
    failures = 0
    for step, shot in zip(steps, shots):
        changed = np.any(shot != clear, axis=2)
        if changed[:34].any() or changed[278:].any():
            print(f"[FAIL] sign crosses the header or credit area at step {step}")
            failures += 1
        if step in returning:
            if changed[90:].any() or not changed[34:80].any():
                print(f"[FAIL] returning sign missing or covering the cast at step {step}")
                failures += 1
            continue
        edge = edges[step]
        # Every exposed row must match the clear shot. None of the hidden
        # lettering or character pixels may leak through holes in the neon lettering.
        if changed[34:edge].any() or (ink[edge:278] & ~changed[edge:278]).any():
            print(f"[FAIL] incorrect cast reveal at step {step}, curtain edge {edge}")
            failures += 1
    if not failures:
        print("[ok] cast curtain hides and reveals whole lines at every stop, HUD stays clear")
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
    failures += check_mappy_hold()
    failures += check_goro_hold()
    failures += check_meowky_walk()
    failures += check_meowky_blink()
    failures += check_neon()
    failures += check_sign_curtain()
    if failures:
        return 1
    print(f"ok: the picture is on the window as agreed in {len(WINDOWS)} window sizes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
