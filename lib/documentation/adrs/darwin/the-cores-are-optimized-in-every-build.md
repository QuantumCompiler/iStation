# ADR 0027 — The cores are optimized in every build

**Status:** Accepted — the user's call, 2026-11-29 (Maintenance item M4) · **Date:** 2026-11-29 · Refines [ADR 0026](two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md)'s personal routine

## Context

[ADR 0026](two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md) makes the personal routine the Debug configuration. Until now that meant every module of the package compiled at `-Onone`: the apps', the screens', and the cores' too.

M4's investigation (2026-11-29, an M3 Max) measured what that cost the development channel that every live pass runs.
- **In the app:** the macOS personal app ran a code-built BIOS looping in RAM at 18 frames a second, 10–11 M instructions a second, against the PS1's 33.9 M.
- **Per frame:** the session's console spent 41.5 ms of CPU on a frame of 566,202 instructions, against the 16.7 ms a frame is given.
- **The counter:** the session's instruction counter, an unspecialized generic call at `-Onone`, added 56% of that. Optimized, it cost nothing.
- **Optimized:** the whole frame cost 2.2 ms.

## Decision

1. **The cores compile at `-O` in the debug configuration too.** The cores are every module the module map marks `derivedFrom:` a reference, today `BusinessR3000A` and `BusinessPS1`. Everything else stays at `-Onone`: the session, the screens, the Data layer, the tests and the apps.
2. **It is one setting in `lib/src/darwin/Package.swift`, which every build path reads.** That means Xcode's personal routine, `swift test`, `lib/scripts/cicd.sh` and the tools that depend on the package by path:
   - `coreOptimization` is `.unsafeFlags(["-O"], .when(configuration: .debug))`;
   - `Module.swiftSettings` adds it to a module derived from a reference;
   - a future core, the PS2's, inherits it by being marked so.
3. **The way back is local.** To step through a core with every local readable, a developer empties `coreOptimization` for that session and never commits it ([DEVELOPER.md](../../assistant/darwin/DEVELOPER.md#the-two-routines)). There is no environment variable: Xcode evaluates the manifest without a shell's environment.
4. **The release configuration is untouched.** The App Store routine and every tool's release build were already optimized.

## Consequences

- **Speed:** the personal app runs the same BIOS at 60 frames a second, 34 M instructions a second. `swift test`'s debug build runs the session's console at 6.3 ms a frame where it took 41.5.
- **The debugger:**
  - Breakpoints in a core still resolve and stop, and stored properties read.
  - A core's locals read "optimized out", and LLDB warns that stepping may behave oddly.
  - Code outside the cores is debugged as before.
- **Unsafe flags:** SwiftPM refuses unsafe flags only in a remote dependency. iStation's package is a dependency only of its own Xcode project and, by path, of its tools, and both accept them.
- **Debug builds compile the cores more slowly**, as an optimized build does.
- **A core's `assert` and `assertionFailure` no longer fire** in `swift test` or the personal build, since `-O` compiles them out. A check a test relies on uses `precondition`. The cores held none of either on 2026-11-29.

## Enforcement

`ArchitectureTests/ProjectRulesTests.swift`:
- `theCoresAreOptimizedInEveryBuild` reads `Package.swift` and fails when:
  - `coreOptimization` isn't exactly `[.unsafeFlags(["-O"], .when(configuration: .debug))]`;
  - `Module.swiftSettings` doesn't add it to the modules marked `derivedFrom:`, and only those;
  - a module's target doesn't take its module's settings, or a test or support target does;
  - an unsafe flag appears anywhere else in the manifest;
  - a compiler directive appears in the manifest, since it could leave the lines read out of the build;
  - no module is marked `derivedFrom:`.
- `theCoreOptimizationCheckCatchesItsViolations` plants each of those in the real manifest's text. It also plants the real settings line hidden in a block comment, or under `#if false`, with another in its place.

The check reads the manifest line by line, its comments dropped by the suite's lexer, so it pins the settings' written form. A refactor of how `Package.swift` writes them updates the check with it.
