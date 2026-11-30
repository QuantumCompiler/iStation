# IST-5m · Sound settings

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.3.0 |
| **Component** | Presentation `settings`: Settings › Audio |
| **Labels** | `settings`, `audio`, `design` |
| **Epic** | Track 5 · The app's design, a screen or flow per item |
| **Blocked by** | [IST-6i](interface-sound.md) |
| **Blocks** | — |
| **Reporter** | the design of 2026-11-21 |
| **Created** | 2026-11-21 |

---

## Summary

With sound crossing the interface (6i), Settings gains an Audio tab: volume with its percentage, "Mute when iStation isn't the active app", and the output, which follows the Mac's sound output. Until then the tab is absent, since there is nothing to set.

## Description

### User story

**As** a player, **I want** an Audio tab in Settings for the volume, muting when iStation isn't the active app, and the output, **so that** I can set how the console's sound plays.

### Background

The design adds the Audio tab to Settings once sound crosses the interface (6i): volume (with its percentage), "Mute when iStation isn't the active app", and the output, which follows the Mac's sound output. Until 6i lands the tab is absent, since there is nothing to set. The item is gated on 6i and 5e; 5e (Settings and its Appearance tab) has shipped, so 6i is the gate left.

### Evidence

1. The design: board `Mac-SettingsAudio`; contract row C26.

## Acceptance criteria

- [ ] **Given** sound crosses the interface, **when** Settings › Audio opens, **then** it matches `Mac-SettingsAudio`, and its settings act on the sound at once.
- [ ] `swift test` and the strict build pass.

## Constraints

- **No UI toolkit in view-models.** View-models import no UI toolkit; the audio engine is an injected service.
- **Settings persist.** Settings persist with defaults.

## Technical approach

| File | Change |
|---|---|
| Presentation `settings` | The Audio tab and its view-model over the audio service (6i) |
| `tests/presentation/settings/` | Defaults, volume persisted, mute applied when the app resigns active |

**Reference.** The design: board `Mac-SettingsAudio`; contract row C26.

## Testing

- **View-model tests for each setting.** Defaults, volume persisted, mute applied when the app resigns active (`tests/presentation/settings/`).
- **A preview matching the board.** Settings › Audio against `Mac-SettingsAudio`.

## Open questions

| Question | Status | Answer |
|---|---|---|
| The design's defaults | `[default]` | Volume 80%, muted when inactive |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them | the user |

## Links

- **Blocked by:** [IST-6i](interface-sound.md) · **Follows from:** 5e, Settings ([Milestone X](../../../assistant/darwin/MILESTONES.md#milestone-x--settings-the-menus-and-every-shortcut)) · **Relates to:** [the design](../../../design/darwin/README.md)
