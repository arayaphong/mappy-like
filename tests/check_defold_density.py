#!/usr/bin/env python3
"""D049 and D050: check native 2x/4x detail and the final monitor pass."""

import argparse

import numpy as np

import check_defold_screen as screen


def check_roof_entry(size):
    # D058: empty sky while queued, then a centered Meowky after the wave.
    # Use live play for both checks. At 4700 three cats are queued in this replay.
    for step in (4700, 3532):
        image = screen.capture(size, "name-entry", step, unfiltered=True)
        assert image[96:160].any(), f"missing roof at {step}"
        assert not image[64:96].any(), f"cat above the roof at {step}"
    image = screen.capture(size, "name-entry", 3550, unfiltered=True)
    # Measure the straight sides of the opening from the black gaps beside the ears.
    gap = np.flatnonzero(~image[218, 670:770].any(axis=1)) + 670
    assert len(gap) and gap[0] + gap[-1] + 1 == 2 * 720, "roof axis moved"
    r, g, b = image[200:270, 688:752].transpose(2, 0, 1)
    pink = (r > .35) & (b > .43) & (b - g > .16) & (r - g > .16)
    xs = np.flatnonzero(pink.any(axis=0)) + 688
    assert len(xs) > 24 and xs[0] + xs[-1] == gap[0] + gap[-1], "Meowky off center"
    print("[ok] cats hidden above the roof and centered inside the arch")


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


def check_mappy_stride(size):
    # D056: follow one planted sole with a stationary camera, including a
    # frame between simulation ticks. The upper body should keep moving.
    for case, step, x in (("wave-clear", 1001, 704), ("replay-pilot-r8-tramps", 1517, 559)):
        centers, poses = [], []
        for tick, fraction in ((step, 1), (step + 1, .5), (step + 1, 1)):
            picture = screen.capture(size, case, tick, unfiltered=True, fraction=fraction)
            contact = np.flatnonzero(picture[1023, x-9:x+10].any(axis=1)) + x - 9
            assert 12 <= len(contact) <= 14 and np.all(np.diff(contact) == 1), (case, tick, contact)
            assert np.all(picture[1024, contact].any(axis=1)), (case, "missing floor")
            centers.append(contact.mean())
            poses.append(picture[960:1024, x-32:x+32].copy())
        assert np.ptp(centers) <= .5, (case, "M02 boot slid", centers)
        assert all(not np.array_equal(poses[1], poses[i]) for i in (0, 2)), (case, "missing half-step")
        print(f"[ok] M02 planted boot in {case}, including the half-step")


def check_mappy_seated(size):
    # D057: replay-wander catches Mappy at 2391. At tick 206 the eyes turn
    # to spirals. The life counter changes before the last visible tick.
    def player(tick):
        picture = screen.capture(size, "replay-wander", 2391 + tick, unfiltered=True)
        floor = picture[1024, 444:508]
        assert floor.any() and np.all(floor == picture[1024, 440]), (tick, "floor obscured")
        return picture[960:1024, 444:508]

    # On the front-facing shock pose, the two dark whiskers on each cheek
    # should be separated by a light strip even at the in-game scale.
    shock = player(0)
    for x in (20, 43):
        cheek = shock[21:30, x].max(axis=1) * 255
        assert cheek[:4].min() < 90 and cheek[4] > 110 and cheek[5:].min() < 90, ("face A", x)

    # The catcher also moves, so compare the maroon boot soles themselves.
    def sole_height(picture, x):
        red, green, blue = picture[41:, x-3:x+4].transpose(2, 0, 1)
        sole = (red > 32/255) & (red > 1.2*blue) & (blue > green)
        assert sole.sum() > 30, ("missing boot sole", x)
        return np.nonzero(sole)[0].mean()

    for tick, raised, planted in ((46, 47, 17), (52, 17, 47)):
        kick = player(tick)
        assert sole_height(kick, planted) - sole_height(kick, raised) > 6, ("M06 kick", tick)
    rest = player(206)
    assert np.array_equal(rest, player(295)), "M06 moved after the spiral eyes appeared"
    # Both hands, both boots and the seat touch the same floor.
    contact = rest[-1].any(axis=1)
    for x in (10, 19, 32, 43, 53):
        assert contact[x-1:x+2].any(), ("floating in M06", x)
    print("[ok] face A whiskers, M06 kicks, seated contacts and final hold at 4x")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scale", type=int, choices=(2, 4))
    scale = parser.parse_args().scale
    screen.still.PROJECTC = screen.ROOT / f"build/defold-{scale}x/project/build/default/game.projectc"
    size = (scale * screen.W, scale * screen.H)
    if scale == 4:
        check_roof_entry(size)
        check_goro_stride(size)
        check_mappy_stride(size)
        check_mappy_seated(size)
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
