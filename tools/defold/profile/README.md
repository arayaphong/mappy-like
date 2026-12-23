# D012 Android profiling

Run `tools/defold/profile/build.sh android` from the repository root with the usual Defold environment.
The script makes a temporary project in the ignored build tree. Bob builds an ARM64 release
engine APK with a debug signature under `build/defold-profile/android`. Its package
`com.mappylike.game.profile` is separate from the normal game. No data is uploaded by the probe.
For a desktop smoke test, use `tools/defold/profile/build.sh linux`.

Launch Mappy D012, leave it in the foreground without interacting and take a screenshot of
the final table after about 42 seconds. Note device model, Android version, refresh rate and
power mode. Repeat with a cold device if results vary. Stop the app and reopen for a new run.

Each column starts from a fixed seed with no player input. R1 is round 1, B3 is the bonus
round 3, R8 is round 8. Each gets two seconds of warmup and twelve seconds of recording.
The probe restarts a scene if the interval between updates exceeds one second, as can happen
when switching apps. The sample includes the normal progression after entering each scene.

- FPS and P50/P95/P99/MAX MS use wall time between Defold update calls. These intervals include
  scheduling and waits. They do not measure GPU presentation times.
- CPU MS uses the difference in process CPU time from os.clock divided by the number of
  intervals. This can include multiple threads and exceed wall time.
- LUA MB is the largest sampled Lua heap size in MiB, including measurement storage.
- GC OBS counts observations of a cleared weak reference, checked once per update.
  Multiple collections between checks can count as one. This does not measure pause time.

The test has no per-frame logging, forced collection or diagnostic overlay during sampling.
The frame sample array and weak reference introduce some overhead. Compare like-for-like runs.
