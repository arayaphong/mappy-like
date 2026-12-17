# Verifier v7: Wander partial roof construction

Acceptance criteria for the next residual bug-E slice:

1. Continue on `reimpl` from committed v6 (`62d6dcf`); do not modify MAME or stored master digests, and do not start BR work.
2. Investigate `replay-wander` frame 3222 from real MAME rasters and drawing evidence, including its surrounding construction frames and the verified roof-corner classifier.
3. A fix is permitted only with a general high-level rendering rule that also preserves the matching `name-entry` construction counterparts and the v6 deferred decision, without changing world simulation or input timing.
4. If the target is the same isolated roof-corner colour class, retain skip 3222 and the 4,763-frame total under the final `deferred` phase, while correcting its stale skip explanation. Preserve every other construction and timing exclusion. `--phase roof` remains available only for a proven general fix with a 4,764-frame total.
5. Run the focused diagnostic replay; update evidence documentation and signed handoff with actual results. No game-source change is required for a deferred result.
6. Pass `git diff --check` and commit the validated investigation; do not push without authorization.

`python3 verifier/v7/verify.py --phase baseline` records the starting skip. `--phase deferred` checks that the target remains excluded with the original total after investigation; `--phase roof` is available only for a proven general fix. Every invocation appends to `verifier/runs/v7.jsonl`; pixel comparisons are run separately and recorded in handoff.
