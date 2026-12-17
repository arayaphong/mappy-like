# Verifier v11: Bonus round-11 second construction picture

Acceptance criteria for the next residual bug-E slice:

1. Continue on `reimpl` from committed v10 (`e804268`); do not modify MAME or stored master digests, and do not start BR work.
2. Investigate `bonus-r11` frame 3273 against real MAME separately from preserved roof-colour frame 3272 and all deferred roof-corner colour exclusions.
3. Establish whether the accepted construction rules already cover the target. If not, use raster evidence and a general high-level rendering rule without changing world simulation or input timing.
4. If matched, remove only skip 3273, raising `bonus-r11` from 2,259 to 2,260 compared frames. Preserve every other exclusion; if it is the same deferred colour class, retain it and record the evidence instead.
5. Run focused surrounding frames, the complete target case, and relevant house-construction regressions, followed by build and coverage checks. Update evidence documentation and signed handoff with actual results.
6. Pass `git diff --check` and commit the validated slice; do not push without authorization.

`python3 verifier/v11/verify.py --phase baseline` records the starting skip. `--phase construction` checks branch, target coverage, residual-skip preservation, the 2,260-frame total, and whitespace. Every invocation appends to `verifier/runs/v11.jsonl`; pixel comparisons are run separately and recorded in handoff.
