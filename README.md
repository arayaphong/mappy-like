# Mappy standalone player

## Purpose

This educational project studies how digital logic circuits worked in older
computers and arcade boards. The Namco board provides a concrete example of
how two processors, shared RAM, interrupt lines, video circuits, input chips,
and a wavetable sound chip work together. The project is intended for education
and is not intended to infringe copyright.

This repository contains the project's own source code and build scripts. Game
ROMs, assets, generated files, and executables are kept out of Git. The build
requires a local copy of the original game archive that you have permission to
use. It does not download game data.

## Implementation

A small Linux C++20 emulator for the Namco board used by Mappy (US). It runs the
original MC6809 program supplied in `mappy.zip`. The build verifies the chip
images, embeds the two CPU program regions in the executable, and packs the
remaining graphics, palette and sound data separately. MAME serves as a hardware
reference. The build and the player work independently of the MAME worktree in
`third_party/mame`, which tests use as the master (`make mame`).

## Work log

1. Checked the supplied ZIP with REA and verified the chip images against the
   Mappy (US) board definition. The build separates the four program images
   from the graphics, palette and sound data.
2. Implemented the board memory map, shared RAM, interrupt and watchdog timing,
   video and sprite rendering, input handling, and wavetable audio. An X11
   window connects the emulated board to the keyboard and screen.
3. Built and tested the player in an isolated folder containing only the
   executable and asset file. Verified boot, coin insertion, start, player
   input after the intro, and generated audio samples. Used MAME as a reference
   for the board behavior and startup screens.

## Build and run

Build with a C++20 compiler, GNU Make 4.3+, Python 3 and the X11 development
headers (`libx11-dev` on Ubuntu). The first build needs network access to fetch
the CPU core. Run with X11 or Xwayland. Audio uses the PulseAudio interface when
available, including on PipeWire desktops.

```sh
make
./build/mappy
```

Keep `mappy.assets` next to the `mappy` executable, or pass its location with
`--assets FILE`. These are the two files needed to run on a matching Linux system.
The original archive is needed only when building. Allow the game's startup
self-test to finish before inserting a coin.

| Key | Control |
| --- | --- |
| `5` / `6` | Insert coin in slot 1 / 2 |
| `1` / `2` | Start a one / two player game |
| `←` / `→` | Move |
| `Space` | Open a door |
| `A` / `D` / `W` | Player 2 left / right / action |
| `F1` / `F2` / `F3` | Service credit / service switch / reset |
| `Esc` | Quit |

Use `--scale 1-4` to change window size or `--mute` to disable audio. For an
X11-free boot check, run `./build/mappy --headless 920 --snapshot /tmp/mappy.ppm`.
The implementation targets the supplied US set and factory settings. The player
uses instruction scheduling rather than an exact electrical simulation.

The build fetches and verifies the MIT-licensed [elmerucr/MC6809](https://github.com/elmerucr/MC6809)
core at a pinned revision. The dependency stays in the build directory. See the
[MAME hardware reference notice](third_party/MAME-NOTICE.md) for attribution.
