# IST-6j · Choosing the renderer

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🟢 Ready |
| **Fix version** | v0.3.0 |
| **Component** | Business `ps1` (the console's settings), Presentation `settings`, Presentation `player` |
| **Labels** | `narrow-interface`, `renderer`, `gap-g11` |
| **Epic** | Track 6 · The narrow interface, an item per gap |
| **Blocked by** | — |
| **Blocks** | — |
| **Reporter** | the design (gap G11), given an interface item by the user's call of 2026-11-21 |
| **Created** | 2026-11-21 |

---

## Summary

Gap G11 of the design: a choice between the software rasterizer and the Metal renderer (contract row C24). This item adds the console setting that picks a renderer, and turns Settings › Video's "Software" text into a picker, once both renderers draw.

## Description

### User story

**As** a player, **I want** Settings › Video to let me pick the software rasterizer or the Metal renderer, **so that** the picture changes renderer between frames once both renderers draw.

### Background

ROADMAP v0.3.0's first line, "A Metal renderer, checked against the software rasterizer", builds the renderer itself and has no document yet. Until it exists, Settings › Video shows "Software" as text (5g), because there is nothing to choose. This item adds the console setting that picks a renderer, and turns the text into a picker, once both renderers draw.

Its gate, 5g, shipped ([Milestone AD](../../../assistant/darwin/MILESTONES.md#milestone-ad--the-picture-on-screen)); the Metal renderer's document joins the gate when it is written.

### Evidence

1. **The design:** board `Mac-SettingsVideo` and contract row C24; the `Layout` board's picture row; gap G11.
2. **Today:** Settings › Video shows "Software" as text (5g), because there is nothing to choose.

## Acceptance criteria

- [ ] **Given** both renderers built, **when** the user opens Settings › Video, **then** it offers the choice and the picture changes renderer between frames.
- [ ] `swift test` and the strict build pass.

## Constraints

- **A plain value across the narrow interface.** The renderer setting is one of ADR 0015 §5's settings crossing the narrow interface: a plain value.
- **The two renderers agree.** The Metal renderer is checked against the software rasterizer (ROADMAP v0.3.0), so switching mid-game changes nothing a guest can see.
- **Settings persist with defaults.**

## Technical approach

| File | Change |
|---|---|
| Business `ps1` | A renderer value among the console's settings (`.software`, `.metal`), applied between frames. |
| Presentation `settings` | The Video tab's renderer picker. |
| Presentation `player` | What `FrameView` draws under the Metal renderer is the Metal renderer's document's to decide, since the core imports no Metal (ADR 0015 §1). |
| `tests/business/ps1/` | Switching between frames keeps VRAM. |
| `tests/presentation/settings/` | The picker appears only with two renderers. |

6b's raw-row upload and shader conversion (decided 2026-11-22) stay the software rasterizer's path, and 5g's screenshots and 5l's thumbnails keep a source of raw rows, or a read-back, under either renderer.

**Reference.** The design: board `Mac-SettingsVideo` and contract row C24; the `Layout` board's picture row.

## Testing

- **`tests/business/ps1/`.** Switching between frames keeps VRAM.
- **`tests/presentation/settings/`.** The picker appears only with two renderers.

## Open questions

| Question | Status | Answer |
|---|---|---|
| Which renderer is the default? | `[default]` | The default renderer is Metal once it passes its comparison with the software rasterizer, software otherwise. |
| When does this item build, and what gates it? | `[default]` | This item builds after the Metal renderer's own document, which the v0.3.0 grooming writes from ROADMAP's first line, and gains that id as a gate then. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |

## Links

- **Blocked by:** — (its gate, 5g, shipped: [Milestone AD](../../../assistant/darwin/MILESTONES.md#milestone-ad--the-picture-on-screen); the Metal renderer's document joins the gate when it is written) · **Blocks:** — · **Relates to:** ROADMAP v0.3.0's first line, "A Metal renderer, checked against the software rasterizer"
