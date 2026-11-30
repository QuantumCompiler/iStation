# IST-6c · The disc readers in a product, and a disc's identity

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🟢 Ready |
| **Fix version** | v0.2.0 |
| **Component** | `DiscKit`: the disc readers and the new Data module `discidentity` |
| **Labels** | `disc-readers`, `disc-identity`, `data-layer`, `design-gap` |
| **Epic** | Track 6 · The narrow interface, an item per gap |
| **Blocked by** | — |
| **Blocks** | [5h · The library reads discs](library-reads-discs.md) |
| **Reporter** | The design of 2026-11-21 (gap G2) |
| **Created** | 2026-11-21 |

---

## Summary

The disc readers exist and are tested but are in no product the apps link, so the library cannot say which console a disc is for or its serial. This item puts them in a `DiscKit` product and adds the one composition the library needs: from a .cue, .iso or .m3u to a console and serial.

## Description

### User story

**As** the app's library, **I want** to read a disc's SYSTEM.CNF from a .cue, .iso or .m3u, **so that** it can say which console the disc is for and its serial (the design's contract rows C14–C17, C35).

### Background

Gap G2 of the [design](../../../design/darwin/README.md). The library can say which console a disc is for and its serial (contract rows C14–C17, C35) only if the app can read the disc's SYSTEM.CNF. The readers exist and are tested:

- `ISO9660(url:)` reads 2,048- and 2,352-byte sectors and finds files, and throws `DiscError.unreadable`, `.notISO9660` or `.truncated`.
- `SystemCNF(text:)` reads the boot key: `BOOT2` means PS2, `BOOT` means PS1, and the serial is normalized (`SLUS-00594`).
- `Playlists.cueTracks(_:)` and `m3uEntries(_:)` resolve the files a .cue or .m3u names.

But they are in no product the apps link, and [CLAUDE.md's codebase map](../../../assistant/darwin/CLAUDE.md#codebase-map) says the readers "join a product with v0.2.0's discs". This item puts them in a product and adds the one composition the library needs: from a .cue, .iso or .m3u to a console and serial.

### Evidence

1. **The products today.** They are `PS1Core`, `EmuKit` and `TraceKit` (`lib/src/darwin/Package.swift:50–53`); none carries the readers.
2. **The readers pass their tests.** Measured, not guessed, 2026-11-21: `swift test --filter 'SystemCNF|Playlists|ISO9660'` passed.

## Acceptance criteria

- [ ] **Given** .cue, .iso and .m3u fixtures, **when** the apps link `DiscKit` and call `DiscIdentity.read(url:)`, **then** it identifies PS1 and PS2 discs and reports each failure as its `DiscError` or `nil`.
- [ ] The new module has its row, card line, [ADR 0002](../../../adrs/darwin/module-map.md) row, tests and scheme; CLAUDE.md's codebase map and the products line say so.
- [ ] `swift test` and the strict build pass.

## Constraints

- **The layer law.** Data modules depend only on Data and Infrastructure; each format reader stays one format, so the composition is its own module.
- **Readers tolerate the unknown.** A truncated or foreign file is `nil` or a thrown error, never a trap.
- **No disc image in the repository.** Fixtures are built in memory in `SupportDiscFixtures`.

## Technical approach

Paths under `lib/src/darwin/`.

| File | Change |
|---|---|
| `Package.swift` | A product, `DiscKit`, with `DataISO9660`, `DataSystemCNF`, `DataPlaylists` and the new module. |
| Data, new module `discidentity` | `Module(.data, "DiscIdentity", uses: ["DataISO9660", "DataSystemCNF", "DataPlaylists"])`: `DiscIdentity.read(url:) throws -> DiscIdentity?` returns the console, serial, format, track or disc count, and the files it reads. `nil` means no SYSTEM.CNF, which is "not a PS1 or PS2 game". |
| `tests/data/discidentity/` | Tests over in-memory images: PS1 and PS2 boot lines, a non-standard executable with no serial, a .cue with two tracks, an .m3u of three discs, and each `DiscError`. |

**Reference.** The design: contract rows C14–C17 and C35 and gap G2 on the `Contract` board; the scan results on `Mac-ScanDone` quote `SystemCNF → nil`, `DiscError.truncated` and `DiscError.unreadable` beside their plain words. In-house: `SystemCNF`'s own tests; `SupportDiscFixtures`.

## Testing

Fixtures are built in memory; no disc image enters the repository.

- **`tests/data/discidentity/`.** The tests above: PS1 and PS2 boot lines, a non-standard executable with no serial, a .cue with two tracks, an .m3u of three discs, and each `DiscError`.
- **`ArchitectureTests`.** Checks the new module's row and edges.

## Open questions

| Question | Status | Answer |
|---|---|---|
| Which product carries the readers? | `[default]` | A `DiscKit` product rather than adding the readers to `EmuKit`: `EmuKit` is Presentation; the readers are Data. |
| Which file of a .cue or .m3u does identification read? | `[default]` | Identification reads the first data track of a .cue and the first entry of an .m3u. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |
## Links

- **Blocks:** [5h · The library reads discs](library-reads-discs.md)
- **Relates to:** [the design](../../../design/darwin/README.md) (gap G2; contract rows C14–C17, C35) · [ADR 0002](../../../adrs/darwin/module-map.md) · [CLAUDE.md's codebase map](../../../assistant/darwin/CLAUDE.md#codebase-map)
