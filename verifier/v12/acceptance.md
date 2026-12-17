# Verifier v12: Round-2 fall through a torn trampoline

Acceptance criteria for the round-2 fall-through fix and the following coverage refresh:

1. Continue on `reimpl`; do not modify MAME, stored master digests, or raw ROM/master artifacts, and do not push without authorization.
2. Reproduce both round-2 shafts on unmodified MAME from a valid falling routine. The upper trampoline must wear from 3 to 4, Mappy must continue in state 5, enter state 6 on the intact lower trampoline, keep `$2033` clear, and then rise.
3. Preserve the round-8 fall-through regressions, including the fatal case with a torn intermediate trampoline, occupied-trampoline behavior, and all unrelated simulation/input timing.
4. Add round-2 left/right semantic regressions: an intact lower trampoline catches Mappy; a torn lower one does not. Keep the no-catcher and off-axis cases fatal.
5. Run the build, focused verifier, complete range/assets checks, relevant state/coverage/scenario checks, and record actual results in a signed handoff entry.
6. After the fix passes, collect `wave-clear` coverage again and run `python3 tests/check_coverage.py --with-mame`; the collected case hash must match the current YAML.
7. Pass `git diff --check` and commit the validated work without pushing until separately authorized.

`python3 verifier/v12/verify.py --phase baseline` records the premature round-2 miss and the preserved fatal controls. `--phase fallthrough` requires both lower catches and all fatal controls. `--phase coverage` additionally checks the `wave-clear.cov` case hash. Every invocation appends to `verifier/runs/v12.jsonl`; MAME probes and full test commands are run separately and recorded in the handoff.
