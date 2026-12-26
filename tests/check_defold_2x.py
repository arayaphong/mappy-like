#!/usr/bin/env python3
"""D049: verify true 2x detail and the final monitor pass. Run make test-defold-2x."""

import numpy as np

import check_defold_screen as screen


def main():
    screen.still.PROJECTC = screen.ROOT / "build/defold-2x/project/build/default/game.projectc"
    size = (2 * screen.W, 2 * screen.H)
    chase = ("replay-pilot-s4-gosenzo-chase", 1714)
    picture = screen.capture(size, *chase)
    assert picture.shape[:2] == size[::-1] and picture[:32].any(), "missing picture or score"

    # All four characters and vector art on the same frame. A doubled 1x
    # image gives zero variation within every 2x2 group, even at edges.
    for name, x, y in (("Gosenzo", 97, 80), ("Goro", 74, 140), ("Meowky", 197, 106),
                       ("Mappy", 195, 153), ("radio", 153, 80), ("roof", 14, 24)):
        patch = picture[y*2:y*2+32, x*2:x*2+32]
        contrast = np.ptp(patch.reshape(16, 2, 16, 2, 3), axis=(1, 3))
        detail = np.any(contrast > 24 / 255, axis=2).sum()
        assert detail > 25, f"{name}: only {detail} cells with subpixel detail"
        print(f"[ok] {name}: {detail} cells with 2x detail")

    pause = (None, 1500, 0)
    menu = screen.capture(size, *pause)
    assert not np.array_equal(menu, screen.capture(size, None, 1500)), "missing pause overlay"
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
