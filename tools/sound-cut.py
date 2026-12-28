#!/usr/bin/env python3
"""sound-cut: extract named SFX/BGM WAV clips from the unmodified MAME master.

    python3 tools/sound-cut.py              extract to assets/local/game/ and check digests
    python3 tools/sound-cut.py --update     extract and record digests in tests/masters/sounds.sha256

Each clip is captured directly from MAME's Namco 15XX stream (192,000 Hz signed
integer samples in [-1024..+1024]) via tools/mame/trace.lua, box-averaged 4:1 to
48,000 Hz 16-bit mono PCM (exact 792 samples per VBlank), and scaled x32 to full
16-bit dynamic range without clipping.
"""

import argparse
import array
import hashlib
import os
import struct
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "lib"))

from master import MASTERS, MasterError, mame_revision  # noqa: E402
from runtime_assets import GAME  # noqa: E402

MAME = ROOT / "tools" / "mame" / "run"
TRACE_LUA = ROOT / "tools" / "mame" / "trace.lua"
DIGESTS_PATH = MASTERS / "sounds.sha256"

SRC_RATE = 192000
DECIMATE = 4
DST_RATE = SRC_RATE // DECIMATE  # 48,000 Hz
PCM_SCALE = 32  # 15XX range [-1024..1024] -> [-32768..32768]

# Active SFX/BGM clips extracted from MAME master `idle`:
# (output path relative to the output directory, first frame inclusive, last frame inclusive)
IDLE_CLIPS = (
    ("audio/sfx_trampoline.wav", 2153, 2167),
    ("audio/sfx_microwave.wav", 2616, 2729),
    ("audio/sfx_item.wav", 2920, 2936),
)

# Active SFX/BGM clips extracted from MAME master `coin-start` (with coin-start.inputs):
COIN_START_CLIPS = (
    ("audio/sfx_coin.wav", 807, 831),
    ("audio/bgm_story_intro.wav", 876, 1132),
    ("audio/bgm_round_start.wav", 1168, 1217),
    ("audio/sfx_death.wav", 1680, 1792),
)

# Isolated BGM/SFX clips triggered cleanly during coin-inserted wait (no attract mute):
# (output path relative to the output directory, mailbox addr hex or trigger spec, first frame inclusive, last frame inclusive)
MAILBOX_CLIPS = (
    ("audio/bgm_main.wav", "4042", 852, 3155),
    ("audio/bgm_main_hurry.wav", "850:40E2:03,850:4042:01", 852, 2579),
    ("audio/bgm_round_clear.wav", "4045", 852, 956),
    ("audio/bgm_game_over.wav", "4043", 852, 1272),
    ("audio/bgm_bonus_intro.wav", "850:404C:01", 852, 1020),
    ("audio/bgm_bonus_play.wav", "850:404B:01", 852, 3067),
    ("audio/bgm_bonus_end.wav", "850:4051:78", 852, 1419),
    ("audio/sfx_extra_life.wav", "4044", 852, 964),
    ("audio/sfx_hurry.wav", "850:4049:01", 852, 972),
    ("audio/sfx_gosenzo.wav", "850:404F:01", 852, 1014),
    ("audio/sfx_bonus_goro.wav", "850:4050:01", 852, 878),
    ("audio/sfx_door.wav", "4052", 852, 866),
    # The name entry's tune ($404D, as long as the entry may last) and the tune after it ($404E);
    # both heard in Master(name-entry) from 13989 and 14406.
    ("audio/bgm_name_entry.wav", "850:404D:01", 852, 2868),
    ("audio/bgm_name_entry_end.wav", "850:404E:01", 852, 1524),
)


class SoundCutError(Exception):
    """Raised when MAME audio capture or digest check fails."""


def capture_scenario_audio(mame_bin, rom_dir, first_frame, last_frame, inputs_path=None,
                           sound_trigger=None):
    """Return dict[frame -> list[int]] of raw 192 kHz 15XX samples for first..last."""
    if not Path(mame_bin).exists():
        raise SoundCutError(f"MAME executable not found: {mame_bin}")
    with tempfile.TemporaryDirectory(prefix="sound-cut-") as tmp:
        tmp_path = Path(tmp)
        trace_bin = tmp_path / "trace.bin"
        env = dict(os.environ)
        env["SDL_VIDEODRIVER"] = "dummy"
        env["SDL_AUDIODRIVER"] = "dummy"
        env["MAPPY_FROM"] = str(first_frame)
        env["MAPPY_FRAMES"] = str(last_frame + 1)
        env["MAPPY_TRACE"] = str(trace_bin)
        if inputs_path is not None:
            env["MAPPY_INPUT"] = str(Path(inputs_path).resolve())
        if sound_trigger is not None:
            env["MAPPY_SOUND_TRIGGER"] = sound_trigger

        proc = subprocess.run(
            [str(Path(mame_bin).resolve()), "mappy",
             "-rompath", str(Path(rom_dir).resolve()),
             "-video", "none", "-sound", "none", "-nothrottle",
             "-skip_gameinfo", "-noreadconfig",
             "-homepath", str(tmp_path),
             "-cfg_directory", str(tmp_path / "cfg"),
             "-nvram_directory", str(tmp_path / "nvram"),
             "-autoboot_script", str(TRACE_LUA)],
            cwd=tmp_path, env=env, stdin=subprocess.DEVNULL,
            capture_output=True, text=True, timeout=120,
        )
        if proc.returncode != 0:
            raise SoundCutError(f"MAME failed (exit {proc.returncode}): {proc.stderr.strip()}")

        audio_by_frame = {}
        with open(trace_bin, "rb") as fp:
            while True:
                hdr = fp.read(40)
                if not hdr:
                    break
                magic, ver, frame, _rtick, _atick, rate, nsamp = struct.unpack("<4sIQQQII", hdr)
                if magic != b"MPNF" or ver != 2 or rate != SRC_RATE:
                    raise SoundCutError(f"Unexpected trace header at frame {frame}: rate={rate}")
                fp.seek(288 * 224 * 4, 1)  # skip raster
                pcm_bytes = fp.read(nsamp * 2)
                if len(pcm_bytes) != nsamp * 2:
                    raise SoundCutError(f"Truncated PCM at frame {frame}")
                audio_by_frame[frame] = struct.unpack(f"<{nsamp}h", pcm_bytes)
        return audio_by_frame


def downsample_and_write_wav(path, raw_samples):
    """Box-average 192 kHz samples 4:1 to 48 kHz 16-bit mono WAV, scaled x32."""
    if len(raw_samples) % DECIMATE != 0:
        raise SoundCutError(f"Sample count {len(raw_samples)} not divisible by {DECIMATE}")
    out = array.array("h")
    for i in range(0, len(raw_samples), DECIMATE):
        avg = (raw_samples[i] + raw_samples[i + 1] + raw_samples[i + 2] + raw_samples[i + 3]) / DECIMATE
        val = int(round(avg * PCM_SCALE))
        if val > 32767:
            val = 32767
        elif val < -32768:
            val = -32768
        out.append(val)
    if sys.byteorder != "little":
        out.byteswap()
    tmp = Path(path).with_suffix(".tmp")
    with wave.open(str(tmp), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(DST_RATE)
        wf.writeframes(out.tobytes())
    tmp.replace(path)


def load_recorded_digests(path):
    if not Path(path).exists():
        raise SoundCutError(f"No recorded sound digests at {path}; run with --update")
    mame_rev = None
    digests = {}
    for line in Path(path).read_text().splitlines():
        words = line.split("#", 1)[0].split()
        if not words:
            continue
        if words[0] == "mame":
            mame_rev = " ".join(words[1:])
        elif len(words) == 2 and len(words[0]) == 64:
            digests[words[1]] = words[0]
        else:
            raise SoundCutError(f"{path}: malformed line: {line!r}")
    return mame_rev, digests


def write_recorded_digests(path, mame_rev, digests):
    lines = [
        "# SHA-256 digests of active SFX/BGM WAV files relative to the output directory.\n",
        "# Regenerate and verify with: python3 tools/sound-cut.py\n",
        f"mame {mame_rev}\n",
    ]
    for name in sorted(digests):
        lines.append(f"{digests[name]}  {name}\n")
    Path(path).write_text("".join(lines))


def cut_all(rom_dir, out_dir, mame_bin):
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    digests = {}

    for clips, inputs_path in (
        (IDLE_CLIPS, None),
        (COIN_START_CLIPS, MASTERS / "coin-start.inputs"),
    ):
        first_frame = min(c[1] for c in clips)
        last_frame = max(c[2] for c in clips)
        audio = capture_scenario_audio(mame_bin, rom_dir, first_frame, last_frame, inputs_path)
        for name, f0, f1 in clips:
            merged = []
            for f in range(f0, f1 + 1):
                if f not in audio:
                    raise SoundCutError(f"Missing audio frame {f} for {name}")
                merged.extend(audio[f])
            out_path = out_dir / name
            out_path.parent.mkdir(parents=True, exist_ok=True)
            downsample_and_write_wav(out_path, merged)
            digests[name] = hashlib.sha256(out_path.read_bytes()).hexdigest()

    with tempfile.TemporaryDirectory(prefix="sound-cut-coin-") as coin_tmp:
        coin_inp = Path(coin_tmp) / "coin_idle.inputs"
        coin_inp.write_text("805 coin1 press\n809 coin1 release\n")
        for name, trigger_spec, f0, f1 in MAILBOX_CLIPS:
            trigger = trigger_spec if ":" in trigger_spec else f"850:{trigger_spec}:01"
            audio = capture_scenario_audio(
                mame_bin, rom_dir, f0, f1, coin_inp, sound_trigger=trigger
            )
            merged = []
            for f in range(f0, f1 + 1):
                if f not in audio:
                    raise SoundCutError(f"Missing audio frame {f} for {name}")
                merged.extend(audio[f])
            out_path = out_dir / name
            out_path.parent.mkdir(parents=True, exist_ok=True)
            downsample_and_write_wav(out_path, merged)
            digests[name] = hashlib.sha256(out_path.read_bytes()).hexdigest()

    return digests


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--update", action="store_true",
                        help="record generated SHA-256 digests in tests/masters/sounds.sha256")
    parser.add_argument("--rom-path", type=Path, default=ROOT)
    parser.add_argument("--out-dir", type=Path, default=GAME)
    parser.add_argument("--mame", type=Path, default=MAME)
    parser.add_argument("--digests", type=Path, default=DIGESTS_PATH)
    args = parser.parse_args()

    try:
        mame_rev = mame_revision()
        digests = cut_all(args.rom_path, args.out_dir, args.mame)
        for name, digest in sorted(digests.items()):
            size = (args.out_dir / name).stat().st_size
            print(f"  {name:22s} {size:8d} B  {digest[:16]}…")

        if args.update or not args.digests.exists():
            write_recorded_digests(args.digests, mame_rev, digests)
            print(f"Recorded {args.digests}")
            return 0

        rec_rev, rec_digests = load_recorded_digests(args.digests)
        if rec_rev != mame_rev:
            print(f"Differs from {args.digests}: MAME {mame_rev}, recorded {rec_rev}", file=sys.stderr)
            return 1
        if set(rec_digests) != set(digests):
            print(f"Differs from {args.digests}: file list {sorted(digests)} != {sorted(rec_digests)}",
                  file=sys.stderr)
            return 1
        for name in sorted(digests):
            if digests[name] != rec_digests[name]:
                print(f"Differs from {args.digests}: {name} SHA-256 {digests[name]}, "
                      f"recorded {rec_digests[name]}", file=sys.stderr)
                return 1
        print(f"Matches {args.digests}")
        return 0
    except (SoundCutError, MasterError, OSError) as error:
        print(f"sound-cut: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
