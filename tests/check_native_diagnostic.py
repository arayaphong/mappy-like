#!/usr/bin/env python3
"""Compare the packaged native diagnostic with the hand-authored MC6809 reference."""

import shutil
import struct
import subprocess
import wave
from pathlib import Path
from tempfile import TemporaryDirectory

BUILD = Path(__file__).resolve().parents[1] / "build"


def main():
    with TemporaryDirectory(prefix="mappy-native-") as directory:
        work = Path(directory)
        package = work / "package"
        package.mkdir()
        shutil.copy2(BUILD / "native-board-diagnostic", package)
        shutil.copy2(BUILD / "diagnostic.assets", package)
        subprocess.run(
            ["./native-board-diagnostic", "diagnostic.assets", "frame.ppm", "tone.wav"],
            cwd=package, check=True,
        )
        reference_image, reference_audio = work / "frame.ppm", work / "tone.wav"
        subprocess.run(
            [str(BUILD / "board-diagnostic"), "--render-media", str(package / "diagnostic.assets"),
             str(reference_image), str(reference_audio)],
            check=True,
        )

        image = (package / "frame.ppm").read_bytes()
        if image != reference_image.read_bytes():
            raise SystemExit("Native framebuffer differs from the MC6809 diagnostic")
        header = b"P6\n288 224\n255\n"
        rgb = image[len(header):]
        colors = set(zip(rgb[::3], rgb[1::3], rgb[2::3]))
        if not image.startswith(header) or len(rgb) != 288 * 224 * 3 or len(colors) < 3:
            raise SystemExit("Expected a 288x224 test pattern with at least three colors")

        audio = package / "tone.wav"
        if audio.read_bytes() != reference_audio.read_bytes():
            raise SystemExit("Native PCM differs from the MC6809 diagnostic")
        with wave.open(str(audio), "rb") as source:
            shape = (source.getnchannels(), source.getsampwidth(), source.getframerate(),
                     source.getnframes())
            if shape != (1, 2, 48000, 6 * 792):
                raise SystemExit(f"Unexpected WAV format or length: {shape}")
            samples = [sample for (sample,) in struct.iter_unpack("<h", source.readframes(shape[3]))]
            if not min(samples) < 0 < max(samples):
                raise SystemExit("Expected a tone with positive and negative PCM values")
        print(f"Matched {len(rgb) // 3} pixels and {len(samples)} samples against MC6809.")


if __name__ == "__main__":
    main()
