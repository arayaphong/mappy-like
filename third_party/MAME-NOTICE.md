# MAME

## MAME as the master for comparison

Tests compare this project's output with MAME, built locally from a git
worktree in `third_party/mame` at the release named in
[`mame.revision`](mame.revision) (`make mame`). MAME as a whole is licensed
under the GPL-2.0-or-later. Its source, build output and binaries stay on the
test machine: `third_party/mame/` and `third_party/mame.git/` are ignored by
this repository, which does not distribute or link MAME. Scripts in
`tools/mame/` drive that local build and are part of this project.
