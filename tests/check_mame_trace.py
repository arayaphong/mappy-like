#!/usr/bin/env python3
"""Tasks M2 and M3: the MAME master's raster and 15XX PCM through tools/mame/trace.lua.

Task 1.1 against the master. MAME always runs unmodified.

1. One fresh MAME run over 7,800 frames gives the recorded raster and PCM
   digests, so a reader that misreads the stream fails, and so does a master
   whose output changed. The run also checks every pixel's alpha, the black
   stretch, the raster digest of each checkpoint frame and the first nonzero
   PCM sample, and that the reader's memory does not grow with the number of
   frames. The script itself fails if a sample x 1,024 is not an exact 16-bit
   integer.
2. With --twice, two fresh MAME processes are also compared frame by frame.
   M2 and M3 showed that MAME repeats exactly from cold boot, so this is only
   needed after moving to another MAME revision, before recording new digests.
3. A trace that ends early, runs long, or whose script fails is reported as a
   TraceError, never as a normal run.
4. pixel-diff.py --live-mame finds no difference between live MAME and the
   stored master (replayed by tools/master-replay.py) over the frames before
   the first sound, so the stored images and a live run agree.

Needs third_party/mame/mappy (make mame) and mappy.zip in the project root.
"""

import argparse
import hashlib
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))

from av_trace import (RASTER_BYTES, TRACE_SAMPLES, MameTrace, TraceError,  # noqa: E402
                      master_sample_tick)
from pixel_compare import compare, peak_rss_kib  # noqa: E402

MAME = ROOT / "third_party" / "mame" / "mappy"
FRAMES = 7800
SHORT_FRAMES = 60
MAX_RSS_GROWTH_KIB = 4 * 1024  # One frame is about 252 KiB.
VIDEO_SHA256 = "cacafbe08955c51bbec008d748f9928145367e6ecdc6e268ddf6698a08ade298"
PCM_SHA256 = "6cc8ceb0b0a319cdfee2679a125a8b3327b927d1196aa3cbef6a3646fced7a42"
SAMPLES = FRAMES * TRACE_SAMPLES  # 24,710,400 at 192,000 Hz
NONZERO_PCM_FRAMES = 898
FIRST_SOUND = (2153, 68, 72)  # frame, sample within the frame, value (units of 1/1,024)
BLACK = range(287, 410)  # frames 287-409: every pixel 0xFF000000
BLACK_PIXEL = (0xFF000000).to_bytes(4, "little")
CHECKPOINTS = {  # frame: raster SHA-256
    0: "03cf64b4afcff7fb89dd8e1a7a38e6c820ebdbb45fb3a009293dd6b953d01e07",
    286: "e5f7a4bc2ade910160d0147afd6c68d88f1ee53781126329890b9b7905a8981e",  # last before black
    410: "5b4abff2b5411e59f103d61886469bc7aa5e565dccf4738ef4784ff6cb5b8379",  # first after black
    834: "429c537588c5582729825ee20d0cce5380f80eed9b0c8176d2a7c3fee3e7135c",  # title
    1536: "3c5da19478ed991213ed629cc7db0a99d1950fb27a323163771b383560592a96",  # characters
    2160: "d729ce8a00083f65785b13eb7733da7b294935bc2718a492cb1958cb28ade122",  # how to play
    3720: "67a5c7fd7516dcdf667e5e732acdc7274ccf3ae98ae7e8550447e106215274d7",  # demo play
    5759: "7d993e77af2ce53cb09ad71266678aa423a6101f37f3a30fbf9630167d922c67",  # TOP 5
    6344: "4cca7b9e3b8b54dc06ac4546a37eb88d424749706f636de4274debcf3167f152",  # title again
    7799: "594b234886d7fda7b5b6c3294b7342314a1b4b927de5383296e86aa8ab4d8a09",
}


def trace(frames, name="MAME", **options):
    return MameTrace(MAME, ROOT, frames, name, **options)


def matched_run(frames):
    with trace(frames, "left MAME") as left, trace(frames, "right MAME") as right:
        result = compare(left, right)
    if result.difference:
        raise SystemExit(result.difference)
    if result.frames != frames:
        raise SystemExit(f"Compared {result.frames} of {frames} frames")
    return result


def first_nonzero(pcm):
    for index in range(0, len(pcm), 2):
        if pcm[index] or pcm[index + 1]:
            return index // 2, int.from_bytes(pcm[index:index + 2], "little", signed=True)
    return None


def check_run(frames):
    """One MAME run: digests, alpha, black stretch, checkpoints and first sound."""
    black, found, sound = [], {}, None
    video, pcm_digest, nonzero = hashlib.sha256(), hashlib.sha256(), 0
    with trace(frames) as run:
        for frame, raster, pcm in run:
            video.update(raster)
            pcm_digest.update(pcm)
            if pcm.count(0) != len(pcm):
                nonzero += 1
                if sound is None:
                    sound = (frame, *first_nonzero(pcm))
            if raster[3::4].count(0xFF) != RASTER_BYTES // 4:
                raise SystemExit(f"Frame {frame}: a pixel has alpha other than 0xFF")
            if raster.count(BLACK_PIXEL) == RASTER_BYTES // 4:
                black.append(frame)
            if frame in CHECKPOINTS:
                found[frame] = hashlib.sha256(raster).hexdigest()
        run.finish()
    return video.hexdigest(), pcm_digest.hexdigest(), nonzero, black, found, sound


def check_reference():
    check_run(SHORT_FRAMES)
    short_rss = peak_rss_kib()
    video, pcm, nonzero, black, found, sound = check_run(FRAMES)
    growth = peak_rss_kib() - short_rss
    for what, got, expected in (("raster SHA-256", video, VIDEO_SHA256),
                                ("PCM SHA-256", pcm, PCM_SHA256),
                                ("frames with nonzero PCM", nonzero, NONZERO_PCM_FRAMES)):
        if got != expected:
            raise SystemExit(f"{what}: {got}, expected {expected}")
    if black != list(BLACK):
        raise SystemExit(f"Black frames are {black[:3]}...{black[-3:]} ({len(black)} frames), "
                         f"expected {BLACK.start}-{BLACK.stop - 1}")
    for frame, expected in CHECKPOINTS.items():
        if found[frame] != expected:
            raise SystemExit(f"Frame {frame}: raster SHA-256 {found[frame]}, expected {expected}")
    if sound != FIRST_SOUND:
        raise SystemExit(f"First nonzero sample (frame, sample, value) {sound}, expected {FIRST_SOUND}")
    if growth > MAX_RSS_GROWTH_KIB:
        raise SystemExit(f"Peak RSS grew by {growth} KiB from {SHORT_FRAMES} to {FRAMES} frames")
    frame, sample, value = sound
    print(f"MAME {FRAMES} frames: {FRAMES * RASTER_BYTES // 4} pixels, {SAMPLES} samples, "
          f"{nonzero} frames with nonzero PCM, peak RSS growth {growth} KiB")
    print(f"raster SHA-256: {video}")
    print(f"PCM SHA-256:    {pcm}")
    print(f"Alpha 0xFF in every pixel; black frames {BLACK.start}-{BLACK.stop - 1}; "
          f"{len(CHECKPOINTS)} checkpoint digests match; first sound at frame {frame}, "
          f"sample {sample}, tick {master_sample_tick(frame, sample)}, value {value}")


def check_twice():
    result = matched_run(FRAMES)
    if (result.video_sha256, result.pcm_sha256) != (VIDEO_SHA256, PCM_SHA256):
        raise SystemExit(f"Two MAME processes matched with digests {result.video_sha256}, "
                         f"{result.pcm_sha256}; recorded {VIDEO_SHA256}, {PCM_SHA256}")
    print(f"Matched {FRAMES} frames from two fresh MAME processes")


def expect_error(description, text, frames, **options):
    try:
        with trace(frames, **options) as run:
            for _ in run:
                pass
            run.finish()
    except TraceError as error:
        if text not in str(error):
            raise SystemExit(f"{description}: expected {text!r} in: {error}")
        print(f"{description}: {str(error).splitlines()[0]}")
        return
    raise SystemExit(f"{description}: no error reported")


def check_live_agrees_with_stored():
    """Live MAME against the stored master replayed as a program under test.

    The replay carries silent PCM, and MAME stays silent until frame 2,153, so
    the first 2,153 frames must match in raster and PCM.
    """
    frames = FIRST_SOUND[0]
    run = subprocess.run([sys.executable, str(ROOT / "tools" / "pixel-diff.py"), "--live-mame",
                          "--frames", str(frames), "--program",
                          str(ROOT / "tools" / "master-replay.py")],
                         capture_output=True, text=True, timeout=600)
    if run.returncode != 0 or f"Matched {frames} frames" not in run.stdout:
        raise SystemExit(f"live MAME against the stored master: exit {run.returncode} "
                         f"{(run.stderr or run.stdout).strip()!r}")
    print(f"Live MAME matches the stored master over frames 0-{frames - 1} (raster and PCM)")


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--twice", action="store_true",
                        help="also compare two MAME processes (after a revision change)")
    args = parser.parse_args()

    check_reference()
    if args.twice:
        check_twice()
    expect_error("trace ends early", "MAME: stream ended in header of frame 10", 11,
                 script_frames=10)
    expect_error("trace runs long", "MAME: data continues after frame 10", 11, script_frames=12)
    expect_error("script fails", "exit status 3", 5, script_frames=0)
    check_live_agrees_with_stored()


if __name__ == "__main__":
    main()
