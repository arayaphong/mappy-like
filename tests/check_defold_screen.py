#!/usr/bin/env python3
"""How the game puts its picture on the window (divergence D005, defold/render/screen.fp): the
arcade monitor's scan lines, from top to bottom, when a logical column is at least three window
pixels wide, and linear sampling without lines in smaller windows.

Gameplay and pause text share the same filter. Capture each with still-diff.py. The
896x1152 picture (still-diff.py --set checks its RGB digest) goes through the same sums as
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
SCALE = 4
assert still.NATIVE == (SCALE * W, SCALE * H)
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
        return at(picture, x - 0.5, y - 0.5)
    sharp, soft = [], []
    for place, scale in ((x, w / pw), (y, h / ph)):
        left = np.floor(place - 0.5)
        part = place - 0.5 - left
        sharp.append(left + np.clip((part - 0.5) * scale + 0.5, 0, 1))
        soft.append(left + part * part * (3 - 2 * part))
    color = (at(picture, *sharp) + at(picture, *soft)) / 2
    # The monitor keeps one period per logical column.
    wave = np.sinc(W / w) * np.cos(2 * np.pi * x * (W / pw))
    line = 1 - DEPTH * (0.5 + 0.5 * wave)
    return np.minimum(color ** 2.2 * line[None, :, None] * GAIN, 1) ** (1 / 2.2)


def capture(size, case=CASE, step=STEP, pause=None, *, unfiltered=False, fraction=1.0):
    with tempfile.TemporaryDirectory(prefix="defold-screen-") as tmp:
        shot = still.defold_picture(still.Run(case, Path(tmp)), step, pause, Path(tmp), size,
                                    unfiltered=unfiltered, fraction=fraction)
    return np.asarray(shot, dtype=float) / 255


def native(case=CASE, step=STEP, pause=None, *, fraction=1.0):
    """The full render target, before window fitting and scanlines."""
    return capture(still.NATIVE, case, step, pause, unfiltered=True, fraction=fraction)


def span(start, stop):
    """Select the native pixels covering [start, stop) in game coordinates."""
    return slice(start * SCALE, stop * SCALE)


def check_mappy_hold():
    # D041: on the last step of M06, a cursor of exactly 1 used to restore
    # the bind pose. Compare just the player, as the lives counter changes.
    def player(step):
        return native("round8", step)[span(240, 256), span(151, 167)]

    resting = player(1880)
    if not np.array_equal(resting, player(1947)) or np.array_equal(resting, player(1948)):
        print("[FAIL] M06 must hold the seated pose until Mappy disappears")
        return 1
    print("[ok] M06 holds through the last visible step before respawn")
    return 0


def check_goro_hold():
    # D046: G03 starts at 1780 and freezes exactly eight cycles later.
    # Include the space above Goro where the bind pose exposed the placard.
    def goro(step, y):
        return native("game-over", step)[span(y-8, y+16), span(190, 213)]

    floating = goro(1780, 82)
    assert floating[8*SCALE:].any() and not floating[:8*SCALE].any()
    # Translating the model can round shading up or down by one RGB unit.
    # Once stopped at the same position, the pose must stay identical.
    caught = goro(1908, 142)
    if np.abs(floating - caught).max() * 255 > 1 + 1e-6 or not np.array_equal(caught, goro(2010, 142)):
        print("[FAIL] Goro must hold G03 without a sign during M06")
        return 1
    print("[ok] G03 holds without a sign from capture until Goro disappears")
    return 0


def check_meowky_walk():
    # D053: two cats walk in opposite directions, one tick out of phase.
    # Each pair holds the first and last step of one paw's support, and the
    # two pairs cover both paws of the 12-tick stride.
    y = 192 * SCALE
    planted = {}
    for step in (1862, 1867, 1868, 1873):
        picture = native("wave-clear", step)
        for x in (136, 190):
            sole = picture[y-1, span(x, x+14)]
            floor = picture[y, span(x, x+14)]
            if not sole.any() or not floor[0].any() or not np.all(floor == floor[0]):
                print(f"[FAIL] MK01 floor contact at step {step}, x={x}")
                return 1
            # D054: the camera stays still. Compare the same paw at
            # both ends of its support. Where two paws are down, the rightmost
            # is the one that stays through the pair.
            pixels = np.flatnonzero(sole.any(axis=1))
            contact = np.split(pixels, np.flatnonzero(np.diff(pixels) > 1) + 1)[-1]
            if step in (1862, 1868):
                planted[x] = contact.mean()
            elif abs(contact.mean() - planted[x]) > 0.5:
                print(f"[FAIL] MK01 planted paw slid at step {step}, x={x}")
                return 1
    print("[ok] MK01 paws meet the floor through a full stride in both directions")
    return 0


def check_meowky_blink():
    # The middle cat is alone on this stretch of floor. Check the raw render
    # so the monitor's scanlines cannot hide a missed floor contact at 4x.
    for step, visible in ((1905, True), (1906, False), (1910, True)):
        picture = native("wave-clear", step)
        body = picture[span(144, 160), span(167, 183)]
        # D111: three stars stand still over the head, also while the cat is not shown.
        stars = body[span(0, 6)].copy()
        if not stars.any():
            print(f"[FAIL] no stars over the cat at step {step}")
            return 1
        if step == 1905:
            first_stars = stars
        elif not np.array_equal(stars, first_stars):
            print(f"[FAIL] the stars must not move during the blink, step {step}")
            return 1
        if visible:
            # D051: the tail, back and head each meet the same floor line.
            floor = body[-1]
            contacts = (floor[span(a, b)].any() for a, b in ((0, 3), (4, 7), (10, 14)))
            # At full scale the top ear reaches the ninth row from the floor.
            if not all(contacts) or body[span(6, 7)].any() or not body[span(7, 8)].any():
                print(f"[FAIL] MK04 must lie flat on the floor at step {step}")
                return 1
        elif body[span(6, 16)].any():
            print(f"[FAIL] MK04 still visible during blink at step {step}")
            return 1
    print("[ok] MK04 rests on the floor, blinks and returns")
    return 0


def check_neon():
    title = native(None, 600)
    # A blue falloff above and below the yellow P. The outer samples catch
    # both a missing blur and accidental double multiplication by alpha.
    for rows in ([68, 66, 64], [114, 117, 118]):
        halo = title[np.array(rows) * SCALE + SCALE//2, 107*SCALE + SCALE//2] * 255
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
        clear, *shots = pool.map(lambda step: native(None, step), [1210] + steps)
    # Step 1210 shows all characters and both lines per character on black.
    ink = clear.any(axis=2)
    assert all(ink[span(row, row+8)].any() for row in (24, 112, 128, 176, 192, 240, 256))
    failures = 0
    for step, shot in zip(steps, shots):
        changed = np.any(shot != clear, axis=2)
        if changed[span(0, 34)].any() or changed[span(278, H)].any():
            print(f"[FAIL] sign crosses the header or credit area at step {step}")
            failures += 1
        if step in returning:
            if changed[span(90, H)].any() or not changed[span(34, 80)].any():
                print(f"[FAIL] returning sign missing or covering the cast at step {step}")
                failures += 1
            continue
        edge = edges[step]
        # Every exposed row must match the clear shot. None of the hidden
        # lettering or character pixels may leak through holes in the neon lettering.
        hidden = span(edge, 278)
        if changed[span(34, edge)].any() or (ink[hidden] & ~changed[hidden]).any():
            print(f"[FAIL] incorrect cast reveal at step {step}, curtain edge {edge}")
            failures += 1
    if not failures:
        print("[ok] cast curtain hides and reveals whole lines at every stop, HUD stays clear")
    return failures


def main():
    picture = native()
    with ThreadPoolExecutor(3) as pool:
        shots = list(pool.map(capture, [size for size, _ in WINDOWS]))
    # Include the score rows in the same pixel comparison as the playfield.
    assert picture[span(0, 16)].any(), "missing score text in the game framebuffer"
    failures = 0
    for (size, lines), shot in zip(WINDOWS, shots):
        scale = min(size[0] / W, size[1] / H)
        w, h = int(W * scale + 0.5), int(H * scale + 0.5)
        x, y = (size[0] - w) // 2, (size[1] - h) // 2
        off = np.abs(shot[y:y + h, x:x + w] - expected(picture, w, h, lines)).max(axis=2) * 255
        around = np.count_nonzero(shot) - np.count_nonzero(shot[y:y + h, x:x + w])
        limit = TOLERANCE if lines else 2  # bilinear sampler and RGB rounding
        bad = int((off > limit + 1e-6).sum())
        ok = bad == 0 and around == 0
        failures += not ok
        print(f"[{'ok' if ok else 'FAIL'}] window {size[0]}x{size[1]}: {'lines' if lines else 'linear'}, "
              f"{bad} pixels off by more than {limit} (largest {off.max():.1f}), "
              f"{'black' if around == 0 else 'NOT black'} around the picture")
    # Pause text uses the overlay mesh, which must also be drawn before scaling.
    pause = native(None, 1500, 0)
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
