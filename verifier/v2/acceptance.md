# Verifier v2: Mappy falling poses after ceiling contact

Acceptance criteria for the second recommended bug-fixing slice:

1. Continue on `reimpl` from the committed DD fix; do not modify MAME or stored master digests.
2. Establish the sprite-selection rule from real replay images and game/draw state, without changing Mappy's position or physics.
3. `name-entry` frames 11071, 11255, and 11256 match pixel-for-pixel. `12500-r2` matches those frames and 14240.
4. Remove those skips and include every target in compared ranges. Expected totals are 13,543 frames for `name-entry` and 14,014 for `12500-r2`.
5. Focused windows 11050–11085, 11240–11270, and 14225–14250 match, followed by both complete replay cases.
6. Build and relevant regression suites pass; documentation and a new signed handoff entry describe actual evidence and checks.
7. `git diff --check` passes before the validated slice is committed.

`python3 verifier/v2/verify.py --phase baseline` records the starting state. `--phase falls` checks branch, target skip removal, compared coverage, totals, and whitespace. Every invocation appends to `verifier/runs/v2.jsonl`; actual pixel comparisons are run separately and recorded in handoff.
