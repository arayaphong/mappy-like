# Mappy standalone player

## Purpose

This educational project studies how digital logic circuits worked in older
computers and arcade boards. The Namco board provides a concrete example of
how two processors, shared RAM, interrupt lines, video circuits, input chips,
and a wavetable sound chip work together. The project is intended for education
and is not intended to infringe copyright.

This repository contains the project's own source code and build scripts. Game
ROMs, generated files, and executables are kept out of Git. The build
requires a local copy of the original game archive that you have permission to
use. It does not download game data.

### First build after checkout

Git includes the font and TSV files in `assets/`. Game images and audio are
local build inputs. Follow [Linux setup](docs/setup.md) for the dependencies
and provide your own authorized `mappy.zip` in the repository root.

```sh
make rip-assets
make check-assets
```

On Linux x86-64, install `dpkg-deb` (package `dpkg`). The first rip downloads
MAME 0.289 and its runtime libraries from Debian (~120 MB), verifies the pinned
SHA-256 hashes, and caches them under `build/mame-bin/`. To use a local binary
offline, run `MAME_BIN=/path/to/mame make rip-assets` with MAME 0.289.

Run these commands from the repository root. The last check is optional.
Both Defold and the SDL game verify the required files before building.
Repeat `make rip-assets` if local media are missing or their checksums change.
The preparation step leaves the tracked font and data untouched.

## Approach

The goal is a reimplementation of Mappy (US) on a modern architecture that
keeps the original's feel: the same motion, speeds, timing and game rules,
written with high-level APIs (SDL2 first, a game engine such as Defold later)
rather than by emulating the board. Alongside it the project builds a
knowledge base of how the board and the game work, readable by people and by
AI tools, and comparison tools that check the reimplementation against the
original.

MAME is the master. It is built from a pinned release in `third_party/mame`
(outside Git) with only the `mappy` driver and runs unmodified. Its output is
recorded once per scenario and stored on the test machine. See the
[roadmap](docs/roadmap.md), the [MAME master](docs/master.md), and the
[knowledge base](knowledge/README.md).

## Working on this project

People and AI tools continuing the work: read [AGENTS.md](AGENTS.md) and the latest entry in
[handoff.md](handoff.md) first, and add a signed handoff entry before you stop.
On a fresh Linux machine, follow [docs/setup.md](docs/setup.md) to get every tool working.

## Tools and tests

The optional source master and developer tools need Python 3, the build dependencies of MAME (SDL2, SDL2_ttf, ALSA,
Xinerama, Xi, Xrandr, OpenGL and fontconfig development packages), and the
game archive `mappy.zip` in the project root. Pillow is used by the tests.

| Command | What it does |
| --- | --- |
| `make mame` | Clones and builds the pinned MAME master in `third_party/mame` |
| `python3 tools/master-record.py idle` | Runs MAME once and stores every distinct frame in `build/master/idle` (outside Git), checked against `tests/masters/idle.sha256` |
| `python3 tools/master-record.py --scripted-play coin-start` | The same for a scripted scenario: the YAML steps press buttons when screen situations appear, and the buttons actually pressed are kept in `tests/masters/coin-start.inputs` |
| `python3 tests/check_scenarios.py [--with-mame]` | Scenarios, situations and input timing |
| `python3 tools/pixel-diff.py --program PROGRAM` | Runs `PROGRAM --headless N --trace-av` and compares its frames with the stored master (raster only); `--live-mame` compares raster and sound with a live MAME run |
| `python3 tests/check_master_av.py` | The comparator against the stored master, with faults injected through `tools/master-replay.py` |
| `python3 tests/check_mame_trace.py` | A live MAME run gives the recorded raster and 15XX audio digests and agrees with the stored master |
| `python3 tools/rom-probe.py {dasm,trace,watch,ram}` | Headless MAME debugger probe for ROM disassembly, execution traces, memory watches, and per-VBlank RAM diffs (raw output in `build/probe/`, outside Git) |
| `python3 tests/check_rom_probe.py [--with-mame]` | Validates `rom-probe` and the `knowledge/` frontmatter and address maps |
| `python3 tools/asset-rip.py` | Extracts active game assets into grouped folders under `assets/` (`sprites/{mappy,goro,meowky,gosenzo,balloon_{red,goro},items,item_scores,multipliers,wave_scores}.png`, `ui/{mappy_logo,namco_logo,round_rose,round_five,round_ten,hurry,music_note,life_badge,game_over}.png`, `house/{bonus_stage,roof,roof_green,roof_blue,roof_attic_{blue,red,green},top5_roof,credit_roof,walls,beam,foundation,foundation_caps,door_normal,door_power,door_power_open}.png`, `fonts/mappy.ttf`, `data/{boot_sprite_test,demo_play_inputs,demo_cat_decisions}.tsv`, checked against `tests/masters/assets.sha256`) and unused raw reference sheets into `tmp/` |
| `python3 tools/sound-cut.py` | Cuts active SFX/BGM WAV clips from the MAME 15XX stream into `assets/audio/` (`bgm_{main,main_hurry,round_start,round_clear,game_over,story_intro,bonus_intro,bonus_play,bonus_end}.wav` and `sfx_{coin,door,trampoline,microwave,item,extra_life,hurry,gosenzo,bonus_goro,death}.wav`, checked against `tests/masters/sounds.sha256`) |
| `make reimpl` | Builds `reimpl/mappy` and the standalone TUI keyboard/joystick setup tool `reimpl/control-setup` (build, TUI control setup, and play guide in Thai: [reimpl/README.md](reimpl/README.md); C++17 + SDL2 + `SDL2_ttf`; run `./reimpl/mappy [--help] [--scene NAME] [--round N] [--no-vsync] [--joystick-config FILE] [--no-joystick]` interactively including `--scene play` and `--scene bonus`, with `5/C` Coin, `1/Enter` Start, Arrows/`A`/`D` Move, `Space/Z/LCtrl` Door, or configure a controller via `./reimpl/control-setup`, or compare via `pixel-diff.py`) |
| `make test-attract` | Builds `reimpl/mappy` and runs the complete 5,902-step no-input attract loop; checks the game-state, draw-command, and sound-event intent baseline without MAME, master recordings, SDL rendering, or media assets |
| `make test-defold` | Branch `defold` only: builds the Defold port (`defold/`, plan in Thai: [docs/defold-port-plan.md](docs/defold-port-plan.md)) and runs all its checks, including the 57 intent baselines and 34 pixel-exact still pictures against `reimpl/mappy`; `tools/defold/bundle.sh` makes stand-alone Linux, Windows and macOS builds in `build/defold-bundle/` |
| `python3 tests/check_range_and_assets.py` | Tests source cleanliness, `--master-start`/`--from`/`--to`/`--checkpoint`, `asset-rip`, `sound-cut`, and `reimpl/mappy` (`idle` `410–1973`, `1975–3639` and `3641–6311` (demo and TOP 5, replaying the recorded Mappy and cat decisions) + `coin-start` `410–1132` bit-for-bit, `coin-start` `1133–2999` + `--scene play` gameplay, Hurry-Up/Gosenzo/Round 2+, Bonus Round `--scene bonus`, `demo-play` & `Top5Scene` substeps) |

Images and sound taken from the game stay out of Git; only their SHA-256
digests are recorded. See the [MAME hardware reference notice](third_party/MAME-NOTICE.md)
for attribution.
