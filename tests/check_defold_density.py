#!/usr/bin/env python3
"""D049 and D050: check native 2x/4x detail and the final monitor pass."""

import argparse

import numpy as np

import check_defold_screen as screen


def check_goro_stride(size):
    # D055: the same paw supports Goro in all three samples. Neither camera
    # moves. Whole steps alone miss the round-one judder at faster refreshes.
    for case, step, x, floor in (("wave-clear", 1861, 538, 768), ("round8", 1501, 553, 384)):
        centers, poses = [], []
        for tick, fraction in ((step, 1), (step + 1, .5), (step + 1, 1)):
            picture = screen.capture(size, case, tick, unfiltered=True, fraction=fraction)
            contact = np.flatnonzero(picture[floor-1, x-10:x+10].any(axis=1)) + x - 10
            assert 5 <= len(contact) <= 7 and np.all(np.diff(contact) == 1), (case, tick, contact)
            assert np.all(picture[floor, contact] == picture[floor, x]), (case, "floor obscured")
            centers.append(contact.mean())
            poses.append(picture[floor-64:floor, x-32:x+16].copy())
        assert np.ptp(centers) <= .5, (case, "G02 planted paw slid", centers)
        assert all(not np.array_equal(poses[1], poses[i]) for i in (0, 2)), (case, "missing half-step")
        print(f"[ok] G02 planted paw in {case}, including the half-step")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scale", type=int, choices=(2, 4))
    scale = parser.parse_args().scale
    screen.still.PROJECTC = screen.ROOT / f"build/defold-{scale}x/project/build/default/game.projectc"
    size = (scale * screen.W, scale * screen.H)
    if scale == 4:
        check_goro_stride(size)
    assert screen.check_meowky_walk(scale) == 0, "Meowky walk"
    assert screen.check_meowky_blink(scale) == 0, "Meowky knockdown or recovery"
    chase = ("replay-pilot-s4-gosenzo-chase", 1714)
    picture = screen.capture(size, *chase, unfiltered=True)
    assert picture.shape[:2] == size[::-1] and picture[:16*scale].any(), "missing picture or score"

    # A doubled image from the previous density has uniform 2x2 groups.
    groups = 8 * scale
    for name, x, y in (("Gosenzo", 97, 80), ("Goro", 74, 140), ("Meowky", 197, 106),
                       ("Mappy", 195, 153), ("radio", 153, 80), ("roof", 14, 24)):
        patch = picture[y*scale:(y+16)*scale, x*scale:(x+16)*scale]
        contrast = np.ptp(patch.reshape(groups, 2, groups, 2, 3), axis=(1, 3))
        detail = np.any(contrast > 24 / 255, axis=2).sum()
        assert detail > 25, f"{name}: only {detail} cells with subpixel detail"
        print(f"[ok] {name}: {detail} cells with {scale}x detail")

    pause = (None, 1500, 0)
    menu = screen.capture(size, *pause, unfiltered=True)
    assert not np.array_equal(menu, screen.capture(size, None, 1500, unfiltered=True)), "missing pause overlay"
    for original, scene, window, lines in (
        (picture, chase, (420, 540), False),
        (picture, chase, (672, 864), True),
        (picture, chase, (1080, 1389), True),
        (menu, pause, (896, 1152), True),
    ):
        expected = screen.expected(original, *window, lines)
        actual = screen.capture(window, *scene)
        error = np.max(np.abs(actual - expected)) * 255
        assert error <= screen.TOLERANCE, f"{window}: largest error {error:.1f}"
        print(f"[ok] {window}: largest error {error:.1f}, scanlines {lines}")


if __name__ == "__main__":
    main()
