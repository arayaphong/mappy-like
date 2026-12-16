# Verifier v3: Goro pose in wave-clear frame 5678

Acceptance criteria for the third recommended bug-fixing slice:

1. Continue on `reimpl` from the committed DE fix; do not modify MAME or stored master digests.
2. Establish Goro's one-frame sprite-selection rule from real replay images and game/draw state, without changing actor positions, AI timing, or physics.
3. `wave-clear` frame 5678 matches pixel-for-pixel, with focused surrounding frames and the previously passing ranges preserved.
4. Remove the 5678 skip and include it in the compared range. The expected total is 981 frames (5020–6000 inclusive).
5. Run the complete `wave-clear` case, build, and relevant regression suites; update documentation and add a signed handoff entry describing actual evidence and checks.
6. `git diff --check` passes before the validated slice is committed.

`python3 verifier/v3/verify.py --phase baseline` records the starting state. `--phase goro` checks branch, target skip removal, compared coverage, total, and whitespace. Every invocation appends to `verifier/runs/v3.jsonl`; actual pixel comparisons are run separately and recorded in handoff.
