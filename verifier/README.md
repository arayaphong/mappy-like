# Verifier index

- 2026-12-16T20:12:08+08:00 — `v1/`: first slice, Meowky chimney offset at 10888–10920. Checks branch/case invariants and records every run; acceptance also requires real MAME comparisons, build/regressions, documentation, and commit. No prior version.
- 2026-12-16T20:39:08+08:00 — `v2/`: second slice, Mappy falling poses at 11071, 11255–11256, and 14240. Adds target-specific coverage/count checks for the two replay cases and preserves v1 unchanged.
- 2026-12-16T21:29:37+08:00 — `v3/`: third slice, Goro's one-frame pose in `wave-clear` frame 5678. Checks target coverage and the 981-frame total while preserving v1 and v2 unchanged.
- 2026-12-16T23:58:35+08:00 — `v4/`: fourth slice, residual bug E outer-wall frames in `idle` 1974, `replay-wander` 2286, and `r12-cat-catch` 2209. Preserves all earlier verifier versions and the other bug E skips.
- 2026-12-17T01:33:57+08:00 — `v5/`: fifth slice, round 12 partial house construction in `r12-cat-catch` 1768 and 2334. Preserves all earlier verifier versions, roof-colour cases, and round 8 exclusions.
- 2026-12-17T07:48:54+08:00 — `v6/`: sixth slice, roof-corner colour investigation in `coin-start` 1996 and 2739. Its final `deferred` phase preserves both exclusions and the 2,588-frame total because no general high-level rule covers the matching `name-entry` counterparts.
- 2026-12-17T07:58:45+08:00 — `v7/`: seventh slice, `replay-wander` 3222 investigation. Its final `deferred` phase keeps the 4,763-frame total after the target proved to be the same isolated roof-corner colour class as v6.
- 2026-12-17T08:05:49+08:00 — `v8/`: eighth slice, the second construction picture in `round12` 1768. Targets a 2,657-frame total with regression coverage for round 8 and r12-cat-catch.
- 2026-12-17T08:12:06+08:00 — `v9/`: ninth slice, the second construction picture in `round8` 1768. Targets a 2,656-frame total while preserving the other round 8 exclusions.
- 2026-12-17T09:10:00+07:00 — `v10/`: tenth slice, later construction pictures in `round8` 2484/3200 and `round12` 2350/2932. Targets 2,658- and 2,659-frame totals while preserving every other exclusion.
- 2026-12-17T09:20:00+07:00 — `v11/`: eleventh slice, the second construction picture in `bonus-r11` 3273. Targets a 2,260-frame total while preserving roof-colour frame 3272 and every other exclusion.
- 2026-12-17 — `v12/`: round-2 falls through torn upper trampolines onto intact lower ones in both outer shafts, preserving the fatal round-8 torn-intermediate control; its coverage phase also checks the refreshed `wave-clear` case hash.
