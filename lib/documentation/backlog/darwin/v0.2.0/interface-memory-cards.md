# IST-6f · The narrow interface: memory cards

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.2.0 |
| **Component** | Business `ps1` (`PS1Console`), Data `memorycard`, Business `session` |
| **Labels** | `narrow-interface`, `memory-cards`, `gap-g8` |
| **Epic** | Track 6 · The narrow interface, an item per gap |
| **Blocked by** | [IST-6e](interface-pads.md) |
| **Blocks** | [IST-5k](memory-cards-pane.md), [IST-6g](interface-save-states.md) |
| **Reporter** | the design of 2026-11-21 |
| **Created** | 2026-11-21 |

---

## Summary

Gap G8 of the design: memory cards live in the app, so a game's saves outlast the console (contract rows C33, C34). This item adds the memory card on the port device 6e ports, `PS1Console`'s members to insert a card's bytes and read them back, and a Data reader for a card's directory.

## Description

### User story

**As** a player, **I want** my memory cards kept by the app, inserted at power-on and written back when the console changes them, **so that** a game's saves outlast the console and the Memory Cards pane (5k) can show what is on each card.

### Background

ProjectPSX has a memory card on the controller port, so the port device 6e ports is where cards plug in. ROADMAP v0.2.0's "Pads and memory cards" line owns this half. The app needs:
- **Insert:** a card's bytes, read from the card file, at power-on.
- **Read back:** the card's bytes when the console has changed them, written to its file.
- **What's on it:** the card's directory, how many of its 15 blocks are used, which the Memory Cards pane shows (5k).

### Evidence

1. **ProjectPSX's card:** `Devices/Input/MemoryCard.cs` is 128 KB, `new byte[128 * 1024]` at `:12`.
2. **The design:** contract rows C33 and C34 and gap G8 on the `Contract` board; `Mac-Cards` shows "3 of 15 blocks".

## Acceptance criteria

- [ ] **Given** a program built in code, **when** cards insert, change and read back through `PS1Console`, **then** it behaves as tested in [Testing](#testing).
- [ ] **Given** code-built cards, **when** the directory reader reads them, **then** it reports blocks used.
- [ ] `swift test` and the strict build pass.

## Constraints

- **The clean room.** The card device comes only from ProjectPSX, iStation's own code and psx-spx ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)).
- **Business imports no Apple framework.** The core holds and hands back bytes; files are the app's.
- **A persisted format reads compatibly.** A persisted format the apps write reads compatibly: the card file is the console's raw 131,072 bytes, so an older one always loads ([ADR 0026](../../../adrs/darwin/two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md) §5).
- **No game data in the repository.** Card fixtures are built in code.

## Technical approach

| File | Change |
|---|---|
| Business `ps1` | The memory card on the port device (6e), `PS1Console.insertMemoryCard(slot:bytes:)`, `memoryCard(slot:) -> [UInt8]?`, `memoryCardChanged(slot:)`. |
| Data, new module `memorycard` | Reads a card's directory from its bytes (blocks used of 15, each save's block count). |
| Business `session` | Between frames, hands a changed card's bytes to a writer the macOS app target supplies; the session opens no file, and the app writes the card file. |
| `tests/business/ps1/` | A program built in code writes a sector; the bytes come back changed. |
| `tests/data/memorycard/` | Directories built in code. |

The `session` (5b) is a Business module, decided 2026-11-22, importing only the standard library and Swift concurrency, its Core constraint.

**Reference.** The design: contract rows C33 and C34 and gap G8 on the `Contract` board; `Mac-Cards` shows "3 of 15 blocks". ProjectPSX: `Devices/Input/MemoryCard.cs`. Public documentation: psx-spx's memory card data format.

## Testing

The tests are hermetic: every card and program is built in code.

- **`tests/business/ps1/`.** A program built in code writes a sector; the bytes come back changed.
- **`tests/data/memorycard/`.** Directories built in code.
- **Round trip.** A card written, read back and inserted again gives the guest the same bytes.

## Open questions

| Question | Status | Answer |
|---|---|---|
| What is the card file's format? | `[default]` | The card file is the raw 131,072-byte image with a `.mcr` extension. It needs no version of its own: it is the console's own format. |
| When does the session write a changed card back? | `[default]` | The session writes a changed card back at most once a second and when play stops. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, with core internals left as open calls, and the screens are gated on them. | the user |

## Links

- **Blocked by:** [IST-6e](interface-pads.md) · **Blocks:** [IST-5k](memory-cards-pane.md), [IST-6g](interface-save-states.md) (with [IST-6d](interface-discs.md))
