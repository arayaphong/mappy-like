# Verifier v5: Round 12 partial house construction

Acceptance criteria for the next residual bug-E slice:

1. Continue on `reimpl` from committed v4 (`4b12ff3`); do not modify MAME or stored master digests, and do not start BR work.
2. Investigate the second construction pictures in `r12-cat-catch` frames 1768 and 2334 from real MAME rasters and drawing evidence, separately from the roof-corner colour frame 1767.
3. Match both target frames pixel-for-pixel without changing world simulation or input timing; retain the already accepted first-picture and respawn-clear rules.
4. Remove only skips 1768 and 2334 from `r12-cat-catch`, raising its compared total from 954 to 956. Preserve all roof-colour, round 8, and other construction exclusions.
5. Run focused surrounding frames, the complete case, build, verifier, and relevant regression suites. Update evidence documentation and signed handoff with actual results.
6. Pass `git diff --check` and commit the validated slice; do not push without authorization.

`python3 verifier/v5/verify.py --phase baseline` records the starting skips. `--phase construction` checks branch, target coverage, residual-skip preservation, the 956-frame total, and whitespace. Every invocation appends to `verifier/runs/v5.jsonl`; pixel comparisons are run separately and recorded in handoff.
