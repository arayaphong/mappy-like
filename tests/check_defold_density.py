#!/usr/bin/env python3
"""D049 and D050: check native 2x/4x detail and the final monitor pass."""

import argparse

import numpy as np

import check_defold_screen as screen


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scale", type=int, choices=(2, 4))
    scale = parser.parse_args().scale
    screen.still.PROJECTC = screen.ROOT / f"build/defold-{scale}x/project/build/default/game.projectc"
    size = (scale * screen.W, scale * screen.H)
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
