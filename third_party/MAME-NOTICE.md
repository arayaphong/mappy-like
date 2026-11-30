# MAME

## MAME as the master for comparison

Tests compare this project's output with MAME, built locally from a git
worktree in `third_party/mame` at the release named in
[`mame.revision`](mame.revision) (`make mame`). MAME as a whole is licensed
under the GPL-2.0-or-later. Its source, build output and binaries stay on the
test machine: `third_party/mame/` and `third_party/mame.git/` are ignored by
this repository, which does not distribute or link MAME. Scripts in
`tools/mame/` drive that local build and are part of this project.

## MAME hardware reference

The board configuration, graphics layouts, input and sound implementations in
this project use the following BSD-3-Clause MAME sources as references:

- `src/mame/namco/mappy.cpp`, `mappy_v.cpp`, `namcoio.cpp`: Nicola Salmoria
- `src/devices/sound/namco.cpp`: Nicola Salmoria and Aaron Giles

Reference revision: `3eb7fdcfb42dd76ef5a0361667e4f1bbde2c99cb`.

Copyright (c) Nicola Salmoria and Aaron Giles, as identified above.
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
   this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.
3. Neither the name of the copyright holder nor the names of its contributors
   may be used to endorse or promote products derived from this software
   without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS “AS IS”
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
