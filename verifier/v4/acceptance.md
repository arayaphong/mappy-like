# Verifier v4: Residual bug E outer-wall frames

Acceptance criteria for the fourth recommended bug-fixing slice:

1. Continue on `reimpl` from committed DF (`514c4a5`); do not modify MAME or stored master digests, and do not start BR work.
2. Use real surrounding rasters to distinguish the first tutorial-house frame and the one-frame respawn clear from construction-progress and roof-colour cases.
3. Match `idle` frame 1974, `replay-wander` frame 2286, and `r12-cat-catch` frame 2209 pixel-for-pixel without changing world simulation or input timing.
4. Remove only those three skips. Their expected compared totals are 5,902, 4,763, and 954 frames respectively. Keep the other residual bug E skips, including `replay-wander` 3222 and all roof-corner colour cases, unchanged.
5. Run focused surrounding frames, the three complete cases, build, and relevant regression suites. Update the bug-E documentation, hardware/state knowledge, and signed handoff with actual evidence and results.
6. Pass `git diff --check` and commit the validated slice; do not push without authorization.

`python3 verifier/v4/verify.py --phase baseline` records the starting skips. `--phase walls` checks branch, target coverage, residual-skip preservation, totals, and whitespace. Every invocation appends to `verifier/runs/v4.jsonl`; pixel comparisons are run separately and recorded in handoff.
