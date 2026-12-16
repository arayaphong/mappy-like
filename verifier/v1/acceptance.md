# Verifier v1: Meowky chimney offset (10888–10920)

Acceptance criteria for the first recommended bug-fixing slice:

1. Work remains on branch `reimpl`; MAME and stored master digests are not modified.
2. The root cause is established from the real replay, with position/draw evidence recorded in project documentation.
3. Frames 10888–10920 match the original pixel-for-pixel in both `name-entry` and `replay-search-name-entry-12500-r2`; no master update is used.
4. Those frames are removed from both skip lists and included in both compared ranges.
5. Full `name-entry` matches 13,540 compared frames and full `12500-r2` matches 14,010 compared frames after this slice, retaining only the other previously documented skips.
6. The reimplementation builds and relevant regression checks pass. Any broader checks that have actually run are recorded accurately in `handoff.md`.
7. `git diff --check` passes and a new signed handoff entry is added before the validated slice is committed.

Run `python3 verifier/v1/verify.py --phase baseline` before editing to establish the starting contract. Run it with `--phase chimney` after editing the case files. The script checks repository/case invariants and appends every result to `verifier/runs/v1.jsonl`; pixel comparisons and builds are run separately and their actual output is recorded in the handoff.
