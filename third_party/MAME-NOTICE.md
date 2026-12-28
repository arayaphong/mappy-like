# MAME

## MAME as the master for comparison

Tests and asset preparation use the same unmodified MAME 0.289 executable.
The original reference revision is recorded in [mame.revision](mame.revision).
MAME as a whole is licensed under GPL-2.0-or-later. This project does not
distribute or link MAME. The scripts in `tools/mame/` belong to this project.

`tools/mame/run`, `make rip-assets` and `make rip-reference-assets` use `MAME_BIN` when supplied.
Otherwise they download Debian's [MAME package](https://packages.debian.org/sid/mame)
and its runtime libraries. Package paths and SHA-256 checksums are in
`mame-linux-amd64.sha256`. Debian provides [source packages](https://sources.debian.org/src/mame/).
The extracted packages, including their copyright notices under `usr/share/doc/`,
stay in the ignored `build/mame-bin/` directory and are never bundled with the game.
