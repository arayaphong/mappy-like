# MAME

## MAME as the master for comparison

Tests compare this project's output with MAME, built locally from a git
worktree in `third_party/mame` at the release named in
[`mame.revision`](mame.revision) (`make mame`). MAME as a whole is licensed
under the GPL-2.0-or-later. Its source, build output and binaries stay on the
test machine: `third_party/mame/` and `third_party/mame.git/` are ignored by
this repository, which does not distribute or link MAME. Scripts in
`tools/mame/` drive that local build and are part of this project.

## Prebuilt runtime for local asset preparation

`make rip-assets` can download Debian's [MAME package](https://packages.debian.org/sid/mame)
and its runtime libraries. Package paths and SHA-256 checksums are in
`mame-linux-amd64.sha256`. Debian provides [source packages](https://sources.debian.org/src/mame/).
The extracted packages, including their copyright notices under `usr/share/doc/`,
stay in the ignored `build/mame-bin/` directory and are never bundled with the game.
