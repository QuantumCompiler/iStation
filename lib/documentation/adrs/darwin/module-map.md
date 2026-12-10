# ADR 0002 — The module map is the layer law's one declaration

**Status:** Accepted · **Date:** 2026-10-31

## Context

[ADR 0001](layer-enforcement.md) fixes the layers and the rule between them. A law stated in prose and again in the build drifts the first time one of them changes; the build and every check must read one declaration.

## Decision

**The `modules` table at the top of `lib/src/darwin/Package.swift` is the one declaration of which module sits in which layer and which modules it may depend on, and this table restates it.** Each `Module(.<layer>, "<Name>", uses: […], testSupport: […], derivedFrom: …)` row (`derivedFrom:` since A2, for a ported module) generates the library target `<Layer><Name>` from `source/<layer>/<name>/` and the test target `<Layer><Name>Tests` from `tests/<layer>/<name>/`. Within the layer bound, a module may depend on exactly the targets its row lists. Shared test fixtures are `Support(.<layer>, "<Name>")` rows (target `Support<Name>`, `tests/support/<name>/`), placed at the lowest layer whose tests use them. The apps in `lib/src/darwin/iStation.xcodeproj` are the entry points; nothing in the package imports them.

The directory naming follows SwiftPM's freedom of `path:`: lowercase module directories, `<Layer><Name>` target names (the default, taken 2026-10-31).

| Layer | Module | May depend on |
|---|---|---|
| infrastructure | `bytes` | — |
| data | `iso9660` | `InfrastructureBytes` |
| data | `systemcnf` | — |
| data | `playlists` | — |
| data | `library` | `DataPlaylists` |
| data | `tracing` | — |
| business | `r3000a` | — |
| business | `ps1` | `BusinessR3000A` |
| business | `session` | `BusinessPS1`, `BusinessR3000A` |
| presentation | `styles` | — |
| presentation | `player` | `BusinessPS1`, `BusinessSession`, `PresentationStyles` |
| presentation | `bios` | `BusinessPS1`, `BusinessSession`, `DataLibrary`, `PresentationStyles` |
| presentation | `library` | `BusinessPS1`, `BusinessSession`, `DataLibrary`, `PresentationStyles` |
| presentation | `acknowledgements` | `PresentationStyles` |
| presentation | `settings` | `PresentationStyles` |
| presentation | `shortcuts` | `PresentationStyles` |
| presentation | `tools` | `BusinessPS1`, `BusinessR3000A`, `BusinessSession`, `DataTracing`, `PresentationStyles` |

The table as of 2026-11-23, after v0.0.1's item 3b retired the library app's 17 other modules ([Milestone F](../../assistant/darwin/MILESTONES.md#milestone-f--the-skeleton-and-both-build-routines)), items 3e and 3f ported `r3000a` and `ps1` from ProjectPSX ([Milestone I](../../assistant/darwin/MILESTONES.md#milestone-i--the-r3000a-interpreter), [Milestone J](../../assistant/darwin/MILESTONES.md#milestone-j--the-ps1-console)), v0.1.0's item 5b added `session` ([ADR 0024](four-layers-and-business-holds-the-session.md)), item 5c `library`, the app's own stored records, with `bios`, the first run and the BIOS pane, item 5d Presentation's `library`, the library of games, with Data's `library` using `playlists` for a .cue's tracks and an .m3u's discs, and item 5e `settings`, the Settings window, and `shortcuts`, the Keyboard Shortcuts sheet. The library products the apps link are `PS1Core` (`BusinessR3000A`, `BusinessPS1` and `BusinessSession`) and `EmuKit` (`DataLibrary` and the Presentation modules); `TraceKit` (`DataTracing`, item 3c) is for personal builds only. `BusinessSession` joined `PS1Core` with 5b because the apps build the session, and run the console only through it: it ships with the cores it runs. `DataLibrary` joined `EmuKit` with 5c because the apps build its store and the screens read what it keeps: it ships with them, and the apps, which link `EmuKit` already, needed no change to link it. `DataPlaylists` ships in `EmuKit` from 5d as `DataLibrary`'s dependency, not as a product target of its own; `DataISO9660` and `DataSystemCNF` join a product with v0.2.0's discs.

## Consequences

- A new module is a row in the map, a row in this table, a name on its layer card, and its source and test directories — in the same change; any one alone fails the check below.
- A module moving layers is a new record superseding this one; the table is history at the date it holds.

## Enforcement

`ArchitectureTests/LayerContextTests.swift` holds this table, the layer cards' **Modules** lines and the mirrored test tree equal to the map, and fails when it cannot find them. `ArchitectureTests/LayeringTests.swift` holds the code to the map ([ADR 0001](layer-enforcement.md)). Both verified against planted violations, 2026-10-31.
