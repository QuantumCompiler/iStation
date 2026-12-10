# ADR 0025 — Tests live in the layer of what they test and never touch the real home folder; the apps reach the user's folders only through the file picker and their own data folders

**Status:** Accepted · **Date:** 2026-11-28 · Supersedes [ADR 0019](tests-live-in-the-layer-of-what-they-test.md)

## Context

[ADR 0019](tests-live-in-the-layer-of-what-they-test.md) (2026-11-14) restated [ADR 0004](tests-mirror-architecture.md)'s rule for the tree the library app's retirement left: the test tree mirrors the source, a test obeys its subject's dependency law, every test is hermetic, and nothing in the package locates a folder of the user's. Its §6 ended: "Only the apps' targets may reach the user's folders, through the system's file picker and their own containers." The reasons still hold: a test tree with its own geography answers "where is this tested?" with a search instead of a path, a test that reaches across layers freely is an undeclared dependency, and a test that reads or writes the user's real files could read or destroy their BIOS dumps, memory cards and settings.

v0.1.0's item 5f, the personal build's Tools pane and debug drawer ([Milestone Y](../../assistant/darwin/MILESTONES.md#milestone-y--the-personal-builds-tools-and-debug-drawer)), records traces in the app. Where they go was decided twice:

- First `~/Traces`, a folder in the home folder, as the design drew it (confirmed 2026-11-22).
- Then, the same day, the personal build's own data folder: `Traces` in its Application Support folder, `local.istation.macos.personal`, with Show in Finder, unless Settings › Personal picks another folder through the file picker, kept by its bookmark (the user's call, 2026-11-22). `~/Traces` was seen to break the guide's invariant **⚠ Tests and previews never touch the real home folder**, whose Rule lets the apps reach the user's folders only through the file picker and their own containers.

The personal build has no container. Its routine (`apps/Config/Personal.xcconfig`, [ADR 0026](two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md)) is unsandboxed, so the folder the system gives it as Application Support is the user's own `~/Library/Application Support`, and the app keeps its data in a folder there named for its own bundle identifier. The macOS app already did so for `library.json` (v0.1.0's item 5c, `iStationApp.libraryURL`), and the guide's "Development runs on the personal channel" called that folder the personal build's "own container". The App Store build's Application Support is inside its sandboxed container. The decision says so in the rule's own words: §6 is widened to name the unsandboxed personal build's own Application Support folder. Everything else carries unchanged.

## Decision

**The test tree follows the architecture, a test is written in the layer of the thing it tests, and every test is hermetic.**

1. **The mirror.** `lib/src/darwin/tests/<layer>/<module>/` mirrors `lib/src/darwin/source/<layer>/<module>/`. A new module brings its test directory in the same change. Beside the four layers, `tests/` holds only `support/` (the shared fixtures) and `architecture/` (`ArchitectureTests`). Each test layer root has its `CLAUDE.md` card.
2. **A test obeys its subject's dependency law.** It imports its module, that module's declared edges (`uses:`) and its declared test support (`testSupport:`), and nothing else of the package. A Data test does not reach into Business for its fixtures.
3. **A behavior spanning layers is tested in the highest layer involved.** For example, the R3000A's tracer writing TraceKit's records is a Business test (`tests/business/r3000a/TracingTests.swift`), which reaches `DataTracing` through `SupportR3000ATrace`.
4. **Shared fixtures and fakes sink like shared code.** Each is a `Support` row in `Package.swift`'s `testSupport` list and becomes a target `Support<Name>` built from `tests/support/<name>/`. It sits at the lowest layer whose tests use it and imports only the modules its row's `uses:` lists, at or below its layer. Today there are four:
   - `SupportSandbox` (infrastructure): `Sandbox`.
   - `SupportDiscFixtures` (data): `makeISO(files:raw:)`, a tiny ISO 9660 image, cooked or raw.
   - `SupportMIPS` (business): `MIPS`, a small R3000A assembler, and the registers by name.
   - `SupportR3000ATrace` (business, using `BusinessR3000A` and `DataTracing`): `TraceKitTracer`.
5. **Tests are hermetic.**
   - No network.
   - Nothing is written outside the test's own `Sandbox`, a uniquely named folder in the system's temporary directory that is removed when the value is released.
   - Never the real home folder or real Application Support.
   - Never the user's BIOS files or games: a test builds its programs, BIOS images and disc images in code (`makeBIOS` in `tests/business/ps1/Harness.swift`, `makeISO`).
   - Never a real emulator. A test runs iStation's own cores in its own process. The GPL oracles (today SwanStation, `tools/swanstation-oracle/`) and the reference (ProjectPSX, `tools/projectpsx-trace/`) are built and run through their tools under `lib/src/darwin/tools/`, never by a test, and `swift test` neither builds nor runs them.
   - Previews follow the same rule and write nowhere ([ADR 0021](presentation-modules-stand-alone-and-preview-sample-data.md) §3).
6. **Nothing in the package locates a folder of the user's.** Code that needs a file takes its URL or its bytes from its caller (`ISO9660(url:)`, `TraceWriter(url:header:)`, `PS1Console.powerOn(bios:)`, since 5f the Tools pane's `TraceRecorderViewModel(folder:home:bios:)` and Settings' `defaultTraceFolder`), so a test hands it a `Sandbox` URL or bytes built in code. A resource the app bundles is read from the `Bundle` its caller names (`Acknowledgement.bundled(for:in:)`, `.main` by default). Only the apps' targets may reach the user's folders: through the system's file picker, and through their own data folders — the App Store build's container, and the unsandboxed macOS personal build's own folder in Application Support, `local.istation.macos.personal`, which it keeps in place of a container (the user's call, 2026-11-22, in 5f). There the macOS app keeps `library.json` and, in the personal build, its `Traces` folder. A folder the person chooses through the file picker, such as Settings › Personal's trace folder, is kept by its bookmark, never located again by path. The tools under `lib/src/darwin/tools/` are outside the package and take the user's files by path.
7. **Every test target runs in the whole app's test action.** The `macOS Personal` scheme (`lib/src/darwin/iStation.xcodeproj/xcshareddata/xcschemes/macOS Personal.xcscheme`) tests exactly the map's test targets and `ArchitectureTests`. ⌘U there runs every test target, and a new module's test target joins the scheme in the same change.

## Consequences

- The test tree is a map of coverage: an empty `tests/<layer>/<module>/` is a visible hole and fails the check.
- Moving a module moves its tests in the same change.
- A test that cannot be written without an upward dependency is exposing a design fault in its subject.
- A cross-layer fixture is a support module's declared edge, not a test's import. `SupportR3000ATrace` re-exports `DataTracing` (`@_exported import`), so the R3000A's tests write and read TraceKit's files while `BusinessR3000A` itself depends on nothing.
- The library app's retirement left `SupportSandbox` in Infrastructure, and no Infrastructure test uses it now: only Data's, Business's and Presentation's tests declare it. It depends on nothing, so any layer's tests may declare it.
- `swift test` and `lib/scripts/cicd.sh --test` need no network, BIOS or game. Any run on the user's BIOS or a real emulator is done by a tool; `tools/gate/run.sh` over the user's BIOS is the user's to start: the user runs it, or tells the agent to and gives the files' paths (the user's call, 2026-11-14).
- A Presentation module's own scheme tests its bundle alone ([ADR 0017](every-presentation-module-has-its-scheme.md)). `macOS Personal` stays the one scheme that tests every bundle.
- The personal build writes into the user's real `~/Library/Application Support/local.istation.macos.personal/` when it runs: its library and its traces. That is the app's own data folder, the personal build's in place of a container, and development runs on that channel, never on the App Store build's ([CLAUDE.md](../../assistant/darwin/CLAUDE.md#development-runs-on-the-personal-channel)). No test, preview or probe writes there: the app target resolves it, and the package is handed its URL.
- Contributors read the hermetic rule as the guide's invariant **⚠ Tests and previews never touch the real home folder** ([CLAUDE.md](../../assistant/darwin/CLAUDE.md#invariants)). Its Rule and sub-rules are §5 and §6 here, and its Enforcement line names `noRealHome`. This record carries the reason and every check. Under the guide's rule for standing rules, a change to that invariant is a superseding record here.

## Enforcement

The module map generates each test target with only its module and its `testSupport:` as declared dependencies, and each `Support` target with its `uses:` ([ADR 0002](module-map.md)). In `ArchitectureTests`:

- `LayerContextTests.testsMirrorTheSource` fails on:
  - a `Module` row with no Swift file under `tests/<layer>/<module>/`;
  - a directory in `tests/` that is not a layer, `support` or `architecture`;
  - a directory in `tests/<layer>/` that mirrors no module;
  - a directory in `tests/support/` with no `Support` row.
- `LayerContextTests.testCardsExist` fails on a test layer without `tests/<layer>/CLAUDE.md`.
- `LayeringTests.testsObeyTheLayerLaw` fails on:
  - a `testSupport:` entry that is not a `Support` row, or that sits above its module's layer;
  - a test file that imports a package target other than its module, the module's `uses:` and its `testSupport:`;
  - a `Support` row whose `uses:` names anything but a module at or below its layer;
  - a support file that imports a package target outside its row's `uses:`.

  It reads only imports of the package's own targets. Among what passes it: an unused `testSupport:` or support `uses:` entry, a UI framework imported by a test or support file below Presentation, and a support row below the lowest layer whose tests use it.
- `LayerContextTests.theXcodeSchemeTestsEveryTarget` fails when `macOS Personal.xcscheme` can't be read, when a map test target (`<Layer><Name>Tests`) or `ArchitectureTests` is not among its testables, and on a testable that is neither. It reads the testables' identifiers only: one marked `skipped = "YES"` passes it.
- `ProjectRulesTests.noRealHome` fails on a line of any Swift file under `source/` or `tests/`, previews and support modules included, that names a way to the real home folder or a folder in it:
  - Foundation's home-folder calls: `homeDirectoryForCurrentUser`, `NSHomeDirectory` (and so `NSHomeDirectoryForUser`);
  - `URL`'s and `FileManager`'s home directories: `.homeDirectory`, and so `homeDirectory(forUser:)`;
  - the system's folder lookups — `url(for:`, `urls(for:`, `NSSearchPathForDirectoriesInDomains` — and the folders they and `URL` name: `applicationSupportDirectory`, `.documentsDirectory`, `.documentDirectory`, `.libraryDirectory`, `.desktopDirectory`, `.downloadsDirectory`, `.cachesDirectory`, `.moviesDirectory`, `.musicDirectory`, `.picturesDirectory`, `.sharedPublicDirectory`, `.trashDirectory`, `.userDirectory`, `.applicationDirectory`, `.autosavedInformationDirectory`;
  - the account database: `getpwuid`, `getpwnam`;
  - the `HOME` variable: `environment["HOME"]`, `getenv("HOME")`;
  - a `~` expanded: `expandingTildeInPath`, and `standardizingPath`, named outright, since a line can't tell whether its path starts with `~`.

  The temporary directory stays allowed: a `Sandbox` lives there. It skips only `tests/architecture/`, whose checks spell those names. It makes no module exception and does not read `apps/`: the apps' targets resolve their own data folders (`iStationApp.dataFolder`, and in the personal build `tracesFolder`), which §6 allows them.
- `ProjectRulesTests.theHomeCheckCatchesItsViolations` plants each of those ways, one to a line, and fails unless `noRealHome`'s check flags exactly those lines — none of the allowed ones planted beside them: the temporary directory, a bundle's resource, a link resolved, a home handed in.
- `ProjectRulesTests.noGameOrFirmwareFiles` ([ADR 0013](shipped-code-derives-only-from-permissive-references.md)) fails on any `.iso .bin .img .cue .m3u .chd .cso .zso .gz .pbp .ecm .pup .rom .mec .nvm` file in the repository outside `.git`, build output and worktrees, so no BIOS or game can be a committed fixture.

Review holds the rest, which has no check:

- no network;
- nothing written outside a `Sandbox`;
- no BIOS or game read from outside the repository;
- no emulator, oracle or reference started from a test (`nothingSpawnsProcesses` reads `source/` and `apps/`, not `tests/`);
- §3's highest layer and §4's lowest layer;
- §6 beyond the names `noRealHome` reads — a home folder spelled as a literal path (`/Users/…`), or reached through a call it doesn't name — and which folder an app's target resolves: its own data folder, never another of the user's;
- a testable left skipped in `macOS Personal`;
- previews writing nowhere.

This record adds no check. The mirror, the test cards and the tests' law were seen to fail on planted violations on 2026-10-31 ([Milestone A](../../assistant/darwin/MILESTONES.md#milestone-a--the-construction)). The scheme check was planted the same day for the `iStation` scheme ([Milestone B](../../assistant/darwin/MILESTONES.md#milestone-b--opening-in-xcode)), and on 2026-11-07 for `macOS Personal`, as was `noRealHome` without its exception, with `NSHomeDirectory()` in a test ([Milestone F](../../assistant/darwin/MILESTONES.md#milestone-f--the-skeleton-and-both-build-routines)). Since 5f (2026-11-28) the Tools pane's and Settings' tests write their traces and folders only inside a `Sandbox`, and the previews' folders sit under a made-up home that nothing reads or writes; the same day `noRealHome` grew from its first four names to the list above, every one of them planted by `theHomeCheckCatchesItsViolations`, which was seen to fail on each before the check named it.
