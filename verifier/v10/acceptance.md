# Verifier v10: Later round 8 and round 12 construction pictures

Acceptance criteria for the next residual bug-E slice:

1. Continue on `reimpl` from committed v9 (`4afa2a9`); do not modify MAME or stored master digests, and do not start BR work.
2. Compare `round8` frames 2484 and 3200 plus `round12` frames 2350 and 2932 against real MAME, separately from their preserved neighbouring roof-colour and construction exclusions.
3. Establish from raster evidence whether the accepted continuous-floor placeholder rule already covers these frames. If not, use a general high-level rendering rule without changing world simulation or input timing.
4. Remove only the four target skips, raising `round8` from 2,656 to 2,658 compared frames and `round12` from 2,657 to 2,659. Preserve every other exclusion.
5. Run focused surrounding frames, complete target cases, `r12-cat-catch` and the three bonus cases that caught the v9 regression, followed by build and relevant regression suites. Update evidence documentation and signed handoff with actual results.
6. Pass `git diff --check` and commit the validated slice; do not push without authorization.

`python3 verifier/v10/verify.py --phase baseline` records the starting skips. `--phase construction` checks branch, target coverage, residual-skip preservation, the expected compared totals, and whitespace. Every invocation appends to `verifier/runs/v10.jsonl`; pixel comparisons are run separately and recorded in handoff.
