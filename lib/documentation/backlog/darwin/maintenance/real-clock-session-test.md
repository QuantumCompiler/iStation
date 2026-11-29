# The real-clock session test measures the debug interpreter, not the pace

**What / why.** 5b's one real-time test is `withTheContinuousClockFramesKeepToTheClockInsteadOfRacing` (`lib/src/darwin/tests/business/session/ConsoleSessionTests.swift:150`, [Milestone U](../../../assistant/darwin/MILESTONES.md#milestone-u--the-console-session-and-the-player)). It fails on a loaded machine, and on a quiet one it can't tell a paced loop from a racing one.

The record from v0.1.0's group run, 2026-11-23 to 2026-11-28. Every rerun passed:
- "7.0 frames in 0.59 s: slower than 15 a second", in 5c's first `lib/scripts/cicd.sh --app darwin --test` and in a reviewer's run, at a load average of about 6.
- 8.0 frames against a floor of 8.83, at a load average of 47 with mutation tests running alongside.
- 2 of 4 full runs of 5d's tree on a loaded machine ([Milestone W](../../../assistant/darwin/MILESTONES.md#milestone-w--the-library-of-files)).

**Measured, not guessed (2026-11-29, method).**
- **Setup:** a scratch copy of the package with the frame loop timed per frame, and probe tests beside the real one. The debug build `swift test` runs, on an M3 Max with 16 cores (12 performance, 4 efficiency), macOS 27.0.
- **Content:** BIOS images built in code only, `Harness.swift`'s.

**The frame costs more than its sixtieth.**
- `shellBIOS()` (`tests/business/session/Harness.swift:24`) copies its stand-in shell into RAM and loops there. That loop is `halt`, `beq zero, zero, -1` (`tests/support/mips/Programs.swift:22`), and it retires 566,202 instructions a frame.
- In the session's console, a frame costs 41.5 ms of CPU (median of 120), 2.5 times the 16.7 ms a frame is given. Debug builds define `PERSONAL_BUILD` (`Package.swift:71`), so that console is `PS1TracingConsole<InstructionCounter>` (`source/business/session/ConsoleSession.swift:6–9`). In `PS1Console` the same frame costs 26.1 ms. Release (`-O`) brings it to 2.1 ms.

**So the test measures the interpreter.**
- **Idle:** the session runs 22.1–24.6 frames a second (10 of 10 windows passed). The loop never sleeps, and `FramePace` starts again on every frame: restarts equalled frames in every window.
- **Window length:** each window runs 0.540–0.603 s for its 0.5 s sleep, because the closing read of `snapshot` waits behind a 42 ms frame on the actor. That is the recorded failures' 0.59 s.
- **The ceiling can't catch racing:** unpaced, with a real clock whose sleeps return at once, the same window ran 24.4 frames a second (3 of 3), inside the ceiling of `elapsed × 60 + 2` (36.4).
- **The test's comment is wrong in debug:** "Unpaced, the code-built BIOS runs thousands of frames in this window" holds only in release. There the paced session ran 57.9–59.7 frames a second with no restarts. Unpaced it ran 478–479, and the ceiling caught it.

**The floor is 1.57 times under idle, so load fails it.**
- Burners in their own processes (`yes`, at default priority):
  - 16: 22.4–23.3 frames a second (5 of 5 passed).
  - 32: 17.8–22.9 (5 of 5 passed).
  - 48 (load ≈ 48): 7.0–9.4, 5 of 5 failed. Each frame took 115 ms of wall time for 44 ms of CPU.
- Threads the test process starts itself (`Thread`, default quality of service):
  - 32: 8.8–13.6 frames a second, 5 of 5 failed.
  - 48: 5.6–7.8, 5 of 5 failed.
- Synchronous tasks occupying the cooperative pool (4 to 20 of them) failed 1 window of 35. The frame loop's tasks run at `.userInitiated`, above them.
- **In place, inside the full `swift test`:** alone it ran 18.0, 19.8 and 21.9 frames a second (3 of 3 passed, load about 6 at start). Two suites at once gave 21.2 and 12.4: one of 2 failed, "8 frames in 0.646 s".

**A BIOS that idles in ROM is cheap.**
- `stuckBIOS()` (`Harness.swift:29`) loops at the reset vector, in ROM. It retires 28,310 instructions a frame. By the ratio, a fetch from the BIOS ROM is charged about 20 times the cycles of one from RAM.
- A frame costs 7.0 ms bare and 8.3 ms in the session, in debug.
- Paced idle: 59.6–59.8 frames a second, no restarts.
- Unpaced: 139.0–141.3, which the ceiling caught 3 of 3 times.
- 48 `yes` processes: 46.9–58.1. 32 threads: 55.1–60.0. 48 threads: 30.8–50.1. All passed.
- 96 threads (six per core): 12.1–22.5, with 2 of 5 windows under 15 a second. No rate floor survives every load.

**The root cause.** The test asserts a wall-clock rate in a build whose frame costs more than its sixtieth.
- **Its floor** measures the debug interpreter's share of a core. That share is 1.57 times the floor when idle, so a load that takes about a third of the frame thread's core fails it.
- **Its ceiling** can't fail there, because an unpaced loop is no faster than a paced one.

Neither `FramePace` nor the frame loop is at fault. The `ManualClock` tests prove the pace exactly, and the release session keeps 60.

**Blast radius.**
- **Tests only.** The App Store routine's session (release) keeps 60 frames a second.
- **CI:** the release pull request's required `build darwin` check runs this debug build through `lib/scripts/cicd.sh --app darwin --test` on GitHub's `xcode-27` image. It hasn't run on any tree since 5b, the last Darwin run being 2026-11-15. On a hosted runner with fewer cores than this Mac the margin is likely thinner (an estimate, not measured).
- **Not this item:** the personal build is Debug, `SWIFT_OPTIMIZATION_LEVEL = -Onone` (`apps/Config/Personal.xcconfig:18`). Its player likely runs a console looping in RAM at about 24 frames a second too. This was measured in the package's debug build only, not in the app. See the Scope note.

**Core constraint(s).**
- **Tests and docs only.** `ConsoleSession`, `FramePace`, the build settings and `cicd.sh` are unchanged. The test is fixed to the session, never the session to the test.
- **The proof of exactly 60 a second stays the `ManualClock` tests'**, over the same `FramePace`.
- **Hermetic**, per the checklist in [CLAUDE.md](../../../assistant/darwin/CLAUDE.md):
  - BIOS images built in code, never Sony's;
  - every wait with `Harness.swift`'s timeout;
  - every load thread ends at its own deadline and is joined before the test returns.
- **No test asserts a wall-clock rate from below.** Load only slows frames, so only a ceiling holds at every load.

**Seam + files.**
- **Business, `session`, tests only:**
  - `tests/business/session/ConsoleSessionTests.swift`: the real-time test and its loaded twin.
  - `tests/business/session/Harness.swift`: the load helper, if it is shared.
  - `tests/business/session/PersonalSessionTests.swift`: the instruction-count check, which needs the personal build's tracer.
- **The real-time test:**
  - It powers on `stuckBIOS()`.
  - It waits, with the timeout, for a first frame and then a later one.
  - It asserts the ceiling over its half-second window.
  - Its comment says what the window proves in which build.
- **Docs:** [DEVELOPER.md](../../../assistant/darwin/DEVELOPER.md)'s `BusinessSessionTests` row says "at least 15, a floor a loaded machine meets", which these numbers refute. MILESTONES is history: the fix's own entry records the correction.

**Reference.**
- [Milestone U](../../../assistant/darwin/MILESTONES.md#milestone-u--the-console-session-and-the-player):
  - the real-time test's bounds, "at most 60 frames a second (+2) and at least 15";
  - the release probe reaching frames 60, 120 and 180 at 1.005, 2.003 and 3.004 s;
  - the mutation runs this item's acceptance follows.
- `poweringOnStartsAtFrameZeroAndRunsNoFrameBeforeASixtiethHasPassed` already fails a loop that never sleeps: one sleeper, and a deadline a sixtieth away.

**Decisions made** (dated):
- 2026-11-29: the cause is the test, not the pace. In `swift test`'s debug build a frame of `shellBIOS()` costs 41.5 ms against 16.7 ms, so the window measures the interpreter. Its floor fails under load: 48 burners, 5 of 5. Its ceiling can't catch racing: unpaced, 24.4 frames a second. (the investigation's finding, measured)
- 2026-11-29: a BIOS idling in ROM restores the window's meaning in debug. `stuckBIOS()` costs 8.3 ms a frame in the session, runs 59.6–59.8 frames a second paced and 139–141 unpaced. (the investigation's finding, measured)

**Open calls:**
- [default: `stuckBIOS()`, already in the harness] Which BIOS the real-time test runs. The alternatives cost more: a new ROM-looping image, or the release configuration for this one test.
- [default: no floor; liveness instead, a later frame within the timeout] What replaces the floor. A floor at `stuckBIOS()`'s cost passes 48 burners but fails 2 of 5 windows at 96 threads. Rate is the `ManualClock` tests' proof.
- [default: in every `swift test`: 3 × `ProcessInfo.activeProcessorCount` threads at default quality of service, for one window, each ending at a deadline] How the loaded twin loads the machine. On this Mac that is 48 threads for about 0.6 s. The other tests' waits are 5 s timeouts.
- [default: in personal builds, at most 30,000 instructions a frame, measured 28,310] The instruction-count check: a deterministic proof that the real-time test's BIOS keeps its frame cheap. Load can't move a count. A frame looping in RAM retires 566,202 and leaves the ceiling no teeth.
- [default: no release-configuration test run is added to `cicd.sh`] Once the debug build's ceiling has teeth, a second configuration costs CI time for no new proof.

**Guardrail(s).** The reproduction becomes a fixture, hermetic and in the session's own tests:
- **The loaded twin:** the real-clock test's assertions under load the test makes itself, 3 × the active processor count of spinning threads beside it. Today's test fails 5 of 5 windows that way at 32 or 48 threads.
- **The instruction count:** in personal builds, the real-time test's BIOS retires at most 30,000 instructions a frame. Its frame then stays under its sixtieth in the build `swift test` runs, and an unpaced loop breaks the ceiling.

**Acceptance criteria:**
- [ ] The real-clock test and its loaded twin pass in `swift test`. The twin runs with 3 × the active processor count of spinning threads; on this Mac that is 48, which fail today's test 5 of 5.
- [ ] Two full `swift test` runs at once pass the real-clock test 5 times out of 5 (today: 1 of 2 failed, "8 frames in 0.646 s").
- [ ] Mutations caught, then restored, and recorded in the milestone:
  - The real-clock test on a clock whose sleeps return at once fails its ceiling in `swift test`'s build. Today 24.4 frames a second pass it.
  - The instruction-count check fails with `shellBIOS()`.
  - `poweringOnStartsAtFrameZeroAndRunsNoFrameBeforeASixtiethHasPassed` still fails a loop that never sleeps.
- [ ] The test's comment and DEVELOPER.md's `BusinessSessionTests` row say what the window proves in each build. No line claims a floor a loaded machine meets.
- [ ] `ConsoleSession.swift`, `FramePace`, `Package.swift`, the xcconfigs and `cicd.sh` are unchanged.
- [ ] `lib/scripts/cicd.sh --test` and `python3 lib/scripts/validate_docs.py lib/documentation` pass.

**Scope note.**
- **Maintenance**, release-agnostic, gated on nothing. It is worth taking before v0.1.0's pull request into `stable`, whose required check runs this test.
- **Interplay with [M4](personal-build-frame-rate.md):** if M4 optimizes the cores in the debug configuration first, `shellBIOS()`'s frame drops to 6.3 ms in `swift test`'s build (measured 2026-11-29). The window then holds 59.7–60.0 frames a second paced, 158.5–160.6 unpaced (caught by the ceiling) and 38.9–45.7 beside 48 threads. The switch to `stuckBIOS()` and the instruction-count check become optional; dropping the floor and adding the loaded twin still stand. Re-measure before building.
- **Out of scope:** the personal build's frame rate, which is M4's. It is Debug at `-Onone`, and its console likely runs below 60 for a BIOS or game running from RAM. It was measured in the app on 2026-11-29: 18 frames a second.
