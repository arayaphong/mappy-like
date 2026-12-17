# Verifier v8: Round 12 second construction picture

Acceptance criteria for the next residual bug-E slice:

1. Continue on `reimpl` from committed v7 (`fdb3a1f`); do not modify MAME or stored master digests, and do not start BR work.
2. Investigate `round12` frame 1768 from real MAME rasters and drawing evidence, separately from the deferred roof-corner colour frame 1767 and from the already fixed `r12-cat-catch` counterpart.
3. Match the target pixel-for-pixel with a general high-level rendering rule, without changing world simulation or input timing; retain all accepted construction and respawn-clear rules.
4. Remove only skip 1768 from `round12`, raising its compared total from 2,656 to 2,657. Preserve every other construction, roof-colour, and timing exclusion.
5. Run focused surrounding frames, complete `round12`, `round8`, and `r12-cat-catch` cases, build, verifier, and relevant regression suites. Update evidence documentation and signed handoff with actual results.
6. Pass `git diff --check` and commit the validated slice; do not push without authorization.

`python3 verifier/v8/verify.py --phase baseline` records the starting skip. `--phase construction` checks branch, target coverage, residual-skip preservation, the 2,657-frame total, and whitespace. Every invocation appends to `verifier/runs/v8.jsonl`; pixel comparisons are run separately and recorded in handoff.
