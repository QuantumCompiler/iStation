# IST-6g · The narrow interface: save states

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.2.0 |
| **Component** | Business `ps1`: `PS1Console`'s save states and every device's state |
| **Labels** | `split-first` `narrow-interface` `save-states` `persisted-format` |
| **Epic** | Track 6 · The narrow interface, an item per gap |
| **Blocked by** | [6d](interface-discs.md), [6f](interface-memory-cards.md) |
| **Blocks** | [5l](save-states-sheet.md) |
| **Reporter** | The design (gap G7) |
| **Created** | 2026-11-21 |

---

## Summary

Gap G7 of the design: the whole console saved at a moment and restored later (contract rows C31, C32). This item, split first, delivers a versioned save-state format and `PS1Console`'s `saveState` and `loadState`, with every device writing and reading its state.

## Description

### User story

**As** a player, **I want** the whole console saved at a moment, **so that** it can be restored later.

### Background

Save states are one of [ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §5's five crossings, and ROADMAP v0.2.0 lists "Save states, versioned". ProjectPSX has none, so this is iStation's own design. Every device must write and read its state:
- the CPU and its coprocessors;
- RAM and the memory map;
- the interrupt controller, timers and DMA;
- the GPU and VRAM (8a);
- the CD-ROM drive (6d's split);
- the ports and cards (6e, 6f);
- the GTE, SPU and MDEC (ROADMAP v0.2.0's second line).

### Evidence

1. **The design's refusal.** The `Mac-StatesVersionError` board quotes `SaveStateError.unsupportedVersion(found: 1, supported: 2...2)`.
2. **No reference to port.** ProjectPSX has no save states.

### Split first

Split before building: one document for the state format and `PS1Console`'s members (this one), then one per device group above, each adding its part with a test.

## Acceptance criteria

- [ ] The split's documents exist, and every device in the console saves and loads its state.
- [ ] **Given** a code-built program has run, **when** its state is saved and loaded, **then** `saveState` and `loadState` round-trip and refuse other formats, tested as the `tests/business/ps1/` row and Testing describe.
- [ ] `swift test` and the strict build pass.

## Constraints

- **The clean room.** iStation's own code over the ported devices; no GPL emulator's save-state format is read or copied ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)).
- **Versioned, never edited.** A save state carries its version, and an older one is refused with a message; each released shape gets a recorded fixture its tests read, never edited ([ADR 0026](../../../adrs/darwin/two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md) §5).
- **No Apple framework in Business.** The state is bytes the app writes.
- **Between frames.** Saving and loading happen between frames, never inside the hot loop.

## Technical approach

| File | Change |
|---|---|
| Business, `ps1` | `PS1Console.saveState() -> PS1SaveState` (format version and bytes); `loadState(_:) throws(PS1SaveStateError)` with `.unsupportedVersion(found:supported:)` and `.corrupt`. Each device gets a `write(to:)` and `read(from:)` over a small byte writer. |
| `tests/business/ps1/` | A round trip after a code-built program runs, with identical following frames; a format 1 fixture refused by format 2 with both numbers. |

**Reference.** The design: contract rows C31 and C32 and gap G7 on the `Contract` board; the refusal on `Mac-StatesVersionError` quotes `SaveStateError.unsupportedVersion(found: 1, supported: 2...2)`. In-house: TraceKit's versioned file header ([reference/trace-formats.md](../../../reference/darwin/trace-formats.md)) and DEVELOPER.md's "Adding a persisted format" recipe.

## Testing

- **Save, load and run on.** After loading, the next N frames' RAM checksums equal those of an uninterrupted run, the way TraceKit's frame records compare runs.
- **A fixture per released format.**

## Open questions

| Question | Status | Answer |
|---|---|---|
| The state's byte layout | `[default]` | One little-endian byte stream with a header (magic, format version, console) and a section per device, each with its own length. A device added later appends a section, and an older loader can skip what it doesn't know only when the version allows it. |
| When the split happens | `[default]` | The split happens before anyone builds: the device groups above each get a document, ordered after the devices they serialize exist. |
| A save state from another format | `[default]` | A save state is refused across formats, never migrated. The design refuses with both formats named. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, with core internals left as open calls, and the screens are gated on them. | the user |

## Links

- **Blocked by:** [6d](interface-discs.md) · [6f](interface-memory-cards.md) · **Blocks:** [5l](save-states-sheet.md) · **Relates to:** [6e](interface-pads.md), 8a (shipped, Milestone AA)
