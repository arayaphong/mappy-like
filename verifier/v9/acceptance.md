# Verifier v9: Round 8 second construction picture

Acceptance criteria for the next residual bug-E slice:

1. Continue on `reimpl` from committed v8 (`a530df7`); do not modify MAME or stored master digests, and do not start BR work.
2. Investigate `round8` frame 1768 from real MAME rasters and drawing evidence, separately from deferred roof-corner colour frame 1767.
3. Match the target pixel-for-pixel with a general high-level rendering rule, without changing world simulation or input timing; retain all accepted construction and respawn-clear rules.
4. Remove only skip 1768 from `round8`, raising its compared total from 2,655 to 2,656. Preserve every other construction, roof-colour, and timing exclusion.
5. Run focused surrounding frames, complete `round8`, `round12`, and `r12-cat-catch` cases, build, verifier, and relevant regression suites. Update evidence documentation and signed handoff with actual results.
6. Pass `git diff --check` and commit the validated slice; do not push without authorization.

`python3 verifier/v9/verify.py --phase baseline` records the starting skip. `--phase construction` checks branch, target coverage, residual-skip preservation, the 2,656-frame total, and whitespace. Every invocation appends to `verifier/runs/v9.jsonl`; pixel comparisons are run separately and recorded in handoff.
