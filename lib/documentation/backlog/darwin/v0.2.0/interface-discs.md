# IST-6d · The narrow interface: discs

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🟢 Ready |
| **Fix version** | v0.2.0 |
| **Component** | Business `ps1` (`PS1Console`), with the macOS app target and Business `session` |
| **Labels** | `split-first`, `narrow-interface`, `cd-rom`, `discs` |
| **Epic** | Track 6 · The narrow interface, an item per gap |
| **Blocked by** | — |
| **Blocks** | [5i](playing-discs.md), [6g](interface-save-states.md) (with [6f](interface-memory-cards.md)) |
| **Reporter** | The design (gap G9, contract row C30) |
| **Created** | 2026-11-21 |

---

## Summary

The console has only a CD-ROM stub, so the app cannot insert, swap or eject a disc (gap G9 of the design, contract row C30). Split first: the CD-ROM drive gets its own document; this item delivers the interface members over it, `insertDisc(_:)`, `ejectDisc()`, the lid, and the `PS1Disc` value the app builds from a .cue, .iso or one entry of an .m3u.

## Description

### User story

**As** the app, **I want** to insert a disc into the console, swap one on a multi-disc game and eject it, **so that** discs play.

### Background

Gap G9 of the design: the app inserts a disc into the console, swaps one on a multi-disc game, and ejects it (contract row C30). ROADMAP v0.2.0's first line already owns the drive and its timing fixes ("against psx-spx, test suites and SwanStation's recorded behaviour"), so the drive is split out before building and this document keeps the interface members over it.

### Evidence

1. Today the console has a CD-ROM stub (`source/business/ps1/DeviceStubs.swift:15`), enough for the BIOS to reach its shell.
2. ProjectPSX takes a disc's file name in its constructor and has a lid (`ProjectPSX/Core/ProjectPSX.cs:29, 75`).
3. ProjectPSX's drive is `Devices/CDROM/CDROM.cs`, `CD.cs`, `Sector.cs` and `TrackBuilder.cs`, and its README names CD-ROM timing as missing.

### Split first

- **The CD-ROM drive and disc images**: its own document, from ROADMAP v0.2.0's first line, ported from ProjectPSX, its timing fixed against psx-spx and the oracle's recorded behaviour.
- **This document**: the interface members over the drive: `insertDisc(_:)`, `ejectDisc()`, the lid, and the `PS1Disc` value the app builds from a .cue, .iso or one entry of an .m3u.

## Acceptance criteria

- [ ] The split's documents exist, and the drive is built.
- [ ] **Given** in-memory discs, **when** `insertDisc`, `ejectDisc` and the lid are used, **then** they work as tested under Testing.
- [ ] `swift test` and the strict build pass.

## Constraints

- **The clean room.** Core code only from ProjectPSX, iStation's own code and public documentation; SwanStation is compared only by what is recorded from its runs ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)).
- **No file I/O in the core.** Business imports no Apple framework, so the core never opens a file: the app supplies sectors.
- **Hot paths stay concrete.** ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §4): sector reads are per sector, never per instruction, with no protocol-typed value on the drive's own path.
- **No disc image in the repository.** Tests build their sectors in memory.

## Technical approach

| File | Change |
|---|---|
| Business, `ps1` (`PS1Console`) | `PS1Console.insertDisc(_ disc: PS1Disc)`, `ejectDisc()`, `isLidOpen`. `PS1Disc` is a value with its track list and a sector-reading function the app supplies. |
| The macOS app target | Builds a `PS1Disc` from `DiscIdentity`'s files ([6c](interface-disc-readers.md)), its sector-reading function reading the bookmarked file. |
| Business `session` | Inserts it and never opens a file (5b: a Business module, decided 2026-11-22, importing only the standard library and Swift concurrency, its Core constraint). |
| `tests/business/ps1/` | Tests with in-memory discs (a data track, an audio track, two discs swapped). |

**Reference.** The design: contract row C30 and gap G9 on the `Contract` board; the opening job on `Mac-PlayerOpening` ("Insert the disc", "Disc 1 of 3"). ProjectPSX: the files named under Evidence, and `toggleCdRomLid()`. Public documentation: psx-spx's CD-ROM chapter.

## Testing

Hermetic tests with in-memory discs.

- **Sector reads.** A sector read reaches the drive.
- **Swaps.** A swap is seen by the guest as a lid open and close.
- **The drive's own guardrails** (timing against recorded oracle behaviour) are its document's.

## Open questions

| Question | Status | Answer |
|---|---|---|
| How does the app supply sectors? | `[default]` | The app supplies sectors through a function value stored once in `PS1Disc`, called once per sector. The core stays free of file I/O and Foundation. |
| How does a disc swap behave? | `[default]` | Swapping discs opens the lid, inserts the next disc and closes it, as a person would. |
| When does the split happen? | `[default]` | The split happens before anyone builds: the drive's document is written with `/istation-backlog-create-item` and takes its own v0.2.0 row ahead of this one. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, with core internals left as open calls, and the screens are gated on them. | the user |
| 2026-11-22 | `session` (5b) is a Business module, importing only the standard library and Swift concurrency, its Core constraint. | — |

## Out of scope

- The CD-ROM drive itself and its timing, with their guardrails (timing against recorded oracle behaviour): the drive's own document, from the split.

## Links

- **Blocked by:** — · **Blocks:** [5i](playing-discs.md), [6g](interface-save-states.md) (with [6f](interface-memory-cards.md)) · **Relates to:** [6c](interface-disc-readers.md) (`DiscIdentity`), ROADMAP v0.2.0's first line (the drive)
