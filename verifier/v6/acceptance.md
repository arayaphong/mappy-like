# Verifier v6: Roof-corner colour in partial house construction

Acceptance criteria for the next residual bug-E slice:

1. Continue on `reimpl` from committed v5 (`98392ec`); do not modify MAME or stored master digests, and do not start BR work.
2. Investigate `coin-start` frames 1996 and 2739 from real MAME rasters and drawing evidence. Preserve the earlier timing decision unless a high-level modern rendering rule explains the pictures without CPU, bus, register, ROM-address, VBlank, or MAME-frame concepts in game code.
3. A fix is permitted only if the same high-level rule also preserves the already matching construction pictures in `name-entry` 6296, 11764, and 12712, without changing world simulation or input timing.
4. If no such rule exists, retain skips 1996 and 2739 and the 2,588-frame `coin-start` total under the final `deferred` phase. Preserve all other roof-colour and construction exclusions. If a valid rule is found, `--phase roof-colour` instead requires only those two skips to be removed and a 2,590-frame total.
5. Run focused counterpart frames and the diagnostic replay; update evidence documentation and signed handoff with actual results. No game-source change is required for a deferred result.
6. Pass `git diff --check` and commit the validated investigation; do not push without authorization.

`python3 verifier/v6/verify.py --phase baseline` records the starting skips. `--phase deferred` checks that the targets remain excluded with the original total after investigation; `--phase roof-colour` is available only for a proven general fix. Every invocation appends to `verifier/runs/v6.jsonl`; pixel comparisons are run separately and recorded in handoff.
