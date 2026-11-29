# The personal build runs the console at under a third of its speed

**What / why.** The macOS personal build is the development channel every live pass and "try it" step runs ([CLAUDE.md](../../../assistant/darwin/CLAUDE.md#development-runs-on-the-personal-channel)). It runs a console whose code loops in RAM at 18 frames a second on an M3 Max: 10–11 M instructions a second, against the PS1's 33.9 M.

[Milestone U](../../../assistant/darwin/MILESTONES.md#milestone-u--the-console-session-and-the-player) recorded the trade-off and estimated "about 13 M instructions a second" at `-Onone`. It concluded: "A BIOS that runs more instructions a frame than that allows shows fewer than 60 frames a second there." This item measures the trade-off in the app, shows where the time goes, and measures a fix and what the fix costs the debugger.

**Measured, not guessed (2026-11-29, M3 Max, macOS 27.0, Xcode 27.1).** All content was built in code, never a Sony file.

**In the app.**
- **The build:** the personal app, built with `lib/src/darwin/scripts/build.sh personal macOS --unsigned`.
- **The run:** the app was launched with `CFFIXED_USER_HOME` on a sandbox folder, so its `library.json` stayed in the scratchpad. That variable doesn't move the defaults domain: the window and panel state the run wrote to `local.istation.macos.personal` was removed afterwards.
- **The BIOS:** a code-built image of `shellBIOS()`'s shape (524,288 bytes, SHA-256 `16eb695ef0b40983…`). It reaches its shell in its first frame, then loops at 0x80030000 in RAM. The library kept it, and Run the BIOS started it.
- **The reading:** the window's subtitle read "Running · frame 87 · 18 frames a second", then 18 again at frames 178 and 273, with the debug drawer open or closed. The drawer read 10–11 M instructions a second.

**Why it is slow.** Xcode's log of that build compiles every package module at `-Onone -enable-testing -g` with `-DDEBUG -DPERSONAL_BUILD`: `BusinessR3000A`, `BusinessPS1`, `BusinessSession` and `DataTracing`, and the app too (`apps/Config/Personal.xcconfig:18`).

**Where the time goes.** A frame of that BIOS retires 566,202 instructions. CPU time a frame, median of 120, in a scratch copy of the package:

| Console | `-Onone` (the personal build, `swift test`) | `-O`, with `PERSONAL_BUILD` | the cores at `-O`, the session at `-Onone` |
|---|---|---|---|
| `PS1Console` | 25.7–26.1 ms | 2.2 ms | 5.0 ms |
| `PS1TracingConsole<NoTracer>` | 25.6 ms | 2.1 ms | 5.0 ms |
| The session's, `PS1TracingConsole<InstructionCounter>` | 40.1–42.1 ms | 2.2 ms | 6.3 ms |

- **The instruction counter (6a's, 5b's):** at `-Onone` it adds 56%, about 25 ns an instruction, and optimized it costs nothing. At `-Onone`, every instruction makes an unspecialized generic call and builds a `RetiredInstruction`.
- **Dropping the counter alone** leaves 25.6 ms a frame: at most 39 frames a second.
- The app's 18 frames a second is under the package's 24 (M3's measure) because the frames share the app's own unoptimized work. That split wasn't measured.

**The fix, measured.** In a scratch copy of `Package.swift`, only the cores were optimized in the debug configuration: `.unsafeFlags(["-O"], .when(configuration: .debug))` on `BusinessR3000A` and `BusinessPS1`, the two modules marked `derivedFrom:`.
- **Xcode accepts it** in the local package. The personal build succeeded, with the cores compiled `-Onone … -O` (the later flag wins) and the session and app left at `-Onone`.
- **The personal app** ran the same BIOS at 60 frames a second (frames 122, then 338) and 34 M instructions a second.
- **`istation-run`**, which depends on the package by path, still builds in release with `-DTRACEKIT` and in debug.

**What it costs the debugger.** Measured with LLDB, using a scratch executable over the cores and the same breakpoints both ways:
- **Unoptimized:** a breakpoint in `R3000A.step()` stops with every local readable (`fetchCycles = 1`).
- **Optimized:**
  - Breakpoints on `R3000A.step()`, `PS1Machine.runSlice()` and `PS1Console.runFrame()` still resolve and stop.
  - Frames are marked `[opt]`, and LLDB warns that "stepping may behave oddly; variables may not be available".
  - Stored properties still read (`currentPC = 3217031168`), but a local doesn't: `fetchCycles = <no location, value may have been optimized out>`.
- **Unaffected:** the session, the screens and the app stay at `-Onone`, fully debuggable.

**`swift test` too.** The same setting reaches the debug test build. There the session's frame drops from 41.5 to 6.3 ms, and 5b's real-clock test holds:
- 59.7–60.0 frames a second paced;
- 158.5–160.6 unpaced, which its ceiling catches;
- 38.9–45.7 beside 48 threads.

See [M3](real-clock-session-test.md).

**Blast radius.**
- **Every live pass on the personal channel runs at under a third of the console's speed:**
  - v0.1.0's gate (a homebrew PS-EXE drawing in the macOS app) would draw at 18 frames a second;
  - v0.2.0's games would run at under a third of their speed;
  - v0.3.0's audio can't be fed by a console this slow.
- **The iOS personal build** is built the same way, Debug at `-Onone`. It wasn't measured.
- **Unaffected:** the App Store routine and `istation-run`'s release build are optimized. In release a frame costs 2.1 ms, and Milestone U recorded frames 60, 120 and 180 at 1.005, 2.003 and 3.004 s.
- **No user data is at stake.**

**Core constraint(s).**
- **The cores are optimized in the personal build** (the user's call, 2026-11-29): `-O` in the debug configuration, for every build path.
- **The personal routine stays what ADR 0026 §1–2 makes it:** the Debug configuration, with `PERSONAL_BUILD`, `get-task-allow` so LLDB and Frida attach, and JIT. Only the cores' optimization changes.
- **The App Store routine is untouched:** its flags, binaries and entitlements stay as they are.
- **Settings and defaults:** the setting lives in `lib/src/darwin/Package.swift`, which every build path reads: Xcode, `swift test`, `lib/scripts/cicd.sh` and the tools by path. It needs no environment variable or local file that a fresh clone lacks.
- **ADR 0015's hot-path rule** (concrete types, or `@inlinable` generics specialized) holds, and the core's code doesn't change.
- **The clean room:** the cores' sources aren't touched, so no provenance line moves.

**Seam + files.**
- **The package manifest:** `lib/src/darwin/Package.swift`. The module map's targets gain the cores' debug optimization, worked out from `derivedFrom:` so a future core (the PS2's) inherits it. Its comment on `settings` says so.
- **Architecture tests:** `lib/src/darwin/tests/architecture/ProjectRulesTests.swift` gains a check that every `derivedFrom:` module, and only those, is optimized in the debug configuration, with its planted violations.
- **Docs:**
  - [DEVELOPER.md](../../../assistant/darwin/DEVELOPER.md): what the personal build optimizes, and how to step through a core unoptimized (the one line to change, never committed);
  - [CLAUDE.md](../../../assistant/darwin/CLAUDE.md)'s Stack & environment;
  - the ⚠ "Release builds carry no tools" sub-rules, whose "The personal routine is the Debug configuration" gains the cores' exception;
  - a new ADR for the standing rule (see Open calls), and ADR 0026's Status line pointing at it.

**Reference.**
- [Milestone U](../../../assistant/darwin/MILESTONES.md#milestone-u--the-console-session-and-the-player)'s note on the personal build's counting and snapshot.
- [ADR 0026](../../../adrs/darwin/two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md), the routines.
- [ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md), the hot paths.
- [M3](real-clock-session-test.md), the real-clock test whose numbers this changes.
- SwiftPM's `unsafeFlags` are refused only in a remote dependency. iStation's package is consumed only by its own Xcode project and, by path, by its tools.

**Decisions made** (dated):
- 2026-11-29: the personal build's console runs at 18 frames a second because every package module compiles at `-Onone`. The instruction counter adds 56% there and nothing optimized; dropping it alone reaches at most 39. (the investigation's finding, measured)
- 2026-11-29: optimizing only the cores in the debug configuration gives the personal app 60 frames a second and 34 M instructions a second. It loses the cores' locals in LLDB while their breakpoints still stop. (the investigation's finding, measured)
- 2026-11-29: the personal build optimizes the cores. The console runs at full speed in every live pass, and a core's locals read "optimized out" in LLDB until a developer flips them back for a session. (the user's call)

**Open calls:**
- [default: `BusinessR3000A` and `BusinessPS1`, every module `derivedFrom:` a reference, and not `session`] Which modules. Adding `BusinessSession` would also specialize the counter; that is unmeasured, and 6.3 ms a frame already leaves 10 ms to spare.
- [default: a new ADR, "The cores are optimized in every build", enforced by `ProjectRulesTests`] Where the rule lives. The personal routine's definition in ADR 0026 is otherwise unchanged.
- [default: DEVELOPER.md names the one line to change for a session spent stepping through a core, never committed] The way back for debugging a core. No environment variable: Xcode's manifest evaluation doesn't see a shell's environment.
- [default: no timing test] The guardrail. CPU time a frame moves with the host and its load, so the source check pins the cause, and the milestone records the in-app measurement.

**Guardrail(s).**
- **The source check:** `ProjectRulesTests` fails when a module `Package.swift` marks `derivedFrom:` isn't optimized in the debug configuration, or when any other module is. Planted violations keep the check honest. Today's `Package.swift` fails it: no core is optimized.
- **The record:** the milestone records the in-app rate on the code-built BIOS, before and after.

**Acceptance criteria:**
- [ ] The macOS personal app, built by `scripts/build.sh personal macOS`, runs a code-built BIOS looping in RAM at 60 frames a second on an M3 Max, the debug drawer reading about 34 M instructions a second. Today: 18, and 10–11 M.
- [ ] Xcode's personal build log shows `-O` for the cores and `-Onone` for every other module. The App Store routine's flags and binaries are unchanged.
- [ ] A breakpoint in a core function still stops in LLDB in the personal build. DEVELOPER.md says what is lost and how to step through a core unoptimized.
- [ ] `istation-run` builds in release with `-Xswiftc -DTRACEKIT` and in debug, and the other tools that depend on the package by path build too.
- [ ] The new check and its planted violations pass. `lib/scripts/cicd.sh --test` and `python3 lib/scripts/validate_docs.py lib/documentation` pass.

**Scope note.**
- **Maintenance**, release-agnostic, gated on nothing. It is worth taking before v0.1.0's gate, the first live pass that draws a picture.
- **Interplay with M3:** taken first, this changes M3's numbers. The real-clock test's frame becomes 6.3 ms, so M3's switch to `stuckBIOS()` and its instruction-count check become optional, while its dropped floor and loaded twin still stand.
- **Out of scope:**
  - the iOS personal build's rate (measure it with this change);
  - the app's own share of a frame at `-Onone`;
  - a lighter instruction counter, which costs nothing once the cores are optimized.
