# IST-6i · The narrow interface: sound

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🟢 Ready |
| **Fix version** | v0.3.0 |
| **Component** | Business `ps1` and `session`: the audio drain; the app's AVAudioEngine output |
| **Labels** | `interface`, `audio`, `spu`, `split-first` |
| **Epic** | Track 6 · The narrow interface, an item per gap |
| **Blocked by** | — |
| **Blocks** | [IST-5m](audio-settings.md) |
| **Reporter** | The design of 2026-11-21 (gap G3, contract row C26) |
| **Created** | 2026-11-21 |

---

## Summary

Gap G3 of the design: the console's audio reaches the speakers (contract row C26). Today the SPU is a stub; this item, split first, adds the interface member that drains the SPU's samples and the app's AVAudioEngine output with its volume and muting, once the SPU is ported from ProjectPSX under its own document.

## Description

### User story

**As** a player, **I want** the console's audio to reach the speakers, with volume and muting, **so that** games play with their sound.

### Background

Audio buffers are one of ADR 0015 §5's five crossings. ProjectPSX's SPU mixes its voices and CD audio and hands the host a byte buffer. Two ROADMAP lines own the work: v0.2.0's "The GTE, SPU and MDEC" (the SPU's port) and v0.3.0's "Audio through Core Audio / AVAudioEngine" (output). The item is split before building (see [Split first](#split-first)).

### Evidence

1. Today the SPU is a stub (`source/business/ps1/DeviceStubs.swift:39`).
2. ProjectPSX's SPU (`Devices/SPU/SPU.cs`, `Voice.cs`) mixes its voices and CD audio and hands the host a byte buffer through `IHostWindow.Play(byte[] samples)` (`SPU.cs:854`, `Host/IHostWindow.cs`).
3. TraceKit's frame records carry an `audioChecksum`, written as 0 today (`tools/istation-run/Sources/main.swift`), ready for oracle comparison once samples exist.

### Split first

- **The SPU**: its own document under v0.2.0's line, ported from ProjectPSX.
- **This document**: the interface member that drains the SPU's samples, and the app's AVAudioEngine output with its volume and muting.

## Acceptance criteria

- [ ] The split's documents exist, and the SPU is built.
- [ ] **Given** a running console, **when** `drainAudio(into:)` is called after a frame, **then** it gives that frame's samples, and the app plays them through AVAudioEngine.
- [ ] `swift test` and the strict build pass.

## Constraints

- **The clean room.** The SPU comes only from ProjectPSX, iStation's own code and psx-spx; an oracle's audio may be recorded and compared, never read ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)).
- **Business imports no Apple framework.** The core hands samples as plain values; AVAudioEngine is the app's.
- **Per-sample code is concrete and allocation-free** ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §4): the drain writes into a buffer the caller owns.

## Technical approach

| File | Change |
|---|---|
| Business, `ps1` | `PS1Console.drainAudio(into:)` writes the 44.1 kHz stereo 16-bit samples made since the last call and returns their count |
| Business `session` (5b) | Drains after each frame into a ring buffer |
| The app side | An AVAudioEngine source node reading the ring buffer, with volume and mute |
| `tests/business/ps1/` | A code-built program keys a voice on; the drained samples are not silent and have the expected count per frame |
| `tests/business/session/` | The ring buffer neither overruns nor underruns at 60 frames a second |

**Reference.** The design: contract row C26 and gap G3 on the `Contract` board. ProjectPSX: `Devices/SPU/SPU.cs`, `Voice.cs`, `Host/IHostWindow.cs`. Public documentation: psx-spx's SPU chapter. In-house: TraceKit's frame records carry an `audioChecksum`, written as 0 today (`tools/istation-run/Sources/main.swift`), ready for oracle comparison once samples exist.

## Testing

- **`tests/business/ps1/`.** A code-built program keys a voice on; the drained samples are not silent and have the expected count per frame.
- **`tests/business/session/`.** The ring buffer neither overruns nor underruns at 60 frames a second.
- **Oracle comparison.** Frame records' audio checksums compared with the oracle's recorded ones once the SPU is ported.

## Open questions

| Question | Status | Answer |
|---|---|---|
| The sample format the core hands out | `[default]` | 44,100 Hz, two channels, 16-bit, the SPU's own rate, with no resampling in the core |
| When the split happens | `[default]` | The split happens before anyone builds: the SPU's document is written under v0.2.0's line first |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, with core internals left as open calls, and the screens are gated on them | the user |

## Out of scope

- The SPU's port itself: its own document under v0.2.0's "The GTE, SPU and MDEC" line.

## Links

- **Blocks:** [IST-5m · Sound settings](audio-settings.md)
- **Relates to:** ROADMAP v0.2.0's "The GTE, SPU and MDEC" and v0.3.0's "Audio through Core Audio / AVAudioEngine" ([ROADMAP](../../../assistant/darwin/ROADMAP.md))
