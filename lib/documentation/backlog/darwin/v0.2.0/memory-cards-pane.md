# IST-5k · Memory cards

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.2.0 |
| **Component** | Presentation `memorycards` (new place), `settings` (the Memory Cards tab) and `library` (Game info's card) |
| **Labels** | `memory-cards`, `settings`, `sidebar-pane` |
| **Epic** | Track 5 · The app's design, a screen or flow per item |
| **Blocked by** | [6f](interface-memory-cards.md) |
| **Blocks** | — |
| **Reporter** | The design of 2026-11-21 |
| **Created** | 2026-11-21 |

---

## Summary

Once cards cross the interface (6f), the design adds Memory Cards to the sidebar (⌘5): a pane listing the cards and their details with Duplicate, Show in Finder and Move to Trash…, its empty state, a Memory Cards tab in Settings with the card policy and the folder, and a game's card in Game info.

## Description

### User story

**As** a player, **I want** to see my memory cards, who uses each and how full it is, and to duplicate, find or trash one, and to choose whether each game gets its own card, **so that** my games' saves are kept and managed without ever being deleted outright.

### Background

With cards crossing the interface (6f), the design adds Memory Cards to the sidebar (⌘5):
- **The pane:** a list of cards with their blocks used, and a card's details: who uses it, blocks, size, last written, file. Duplicate, Show in Finder and Move to Trash… sit beside them.
- **Empty state:** "No memory cards yet".
- **Settings › Memory Cards:** each game gets its own card, made the first time it saves, or all games share two cards. The tab also shows the folder.
- **Game info:** shows a game's card.

Move to Trash confirms, with `FileManager.trashItem(at:)` and the file under Details, and can be undone from the Trash in the Finder.

## Acceptance criteria

- [ ] **Given** the Memory Cards pane, its empty state, the Trash confirmation and Settings › Memory Cards, **when** each is shown, **then** it matches its board, and ⌘5 opens the pane.
- [ ] **Given** a game that has saved, **when** the app is quit and relaunched, **then** the game's saves survive.
- [ ] `swift test` and the strict build pass.

## Constraints

- **The least destructive option.** A card goes to the Trash, never an outright delete.
- **Settings persist with defaults; the console's own format.** Settings persist with defaults; the card files are the console's own format (6f).
- **No UI toolkit in view-models.** View-models import no UI toolkit; file operations are an injected service.

## Technical approach

| File | Change |
|---|---|
| Presentation, new place `memorycards` | The pane's view-model over a card store (list, duplicate, trash) and the directory reader (6f); views and previews per state. |
| Presentation `settings` | The Memory Cards tab. |
| Presentation `library` | Game info's memory card fact. |
| `tests/presentation/memorycards/` | List, empty, duplicate, trash confirming first; settings defaults. |

The app side: cards in `…/Application Support/iStation/Memory Cards/`, inserted by the session at power-on per the policy.

**Reference.** The design: boards `Mac-Cards`, `Mac-CardsEmpty`, `Mac-CardDelete` and `Mac-SettingsCards`; contract rows C33 and C34; the `Processes` board's file table; the scripted flow "memory cards" in `tools/check.mjs`.

## Testing

- **View-model tests.** Each state and action, over a fake store.
- **Previews.** A preview per board's state.
- **Gate:** `swift test` and the strict build.

## Open questions

| Question | Status | Answer |
|---|---|---|
| The card policy's default | `[default]` | Each game gets its own card, made the first time it saves; sharing two cards is the setting's other choice. The design's decision. |
| Deleting a card on the iPhone | `[default]` | The iPhone has no Trash, so the iPhone's delete says it can't be undone. That is [5n](../ios/v0.4.0/iphone-library-and-settings.md)'s to draw. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |
| 2026-11-23 | 5d, one of this item's gates (the library and Game info), shipped ([Milestone W](../../../assistant/darwin/MILESTONES.md#milestone-w--the-library-of-files)). | — |
| 2026-11-28 | 5e, this item's other gate (Settings and its tabs), shipped ([Milestone X](../../../assistant/darwin/MILESTONES.md#milestone-x--settings-the-menus-and-every-shortcut)), leaving 6f as the only gate. | — |

## Links

- **Blocked by:** [6f](interface-memory-cards.md) · **Follows from:** 5d (shipped, [Milestone W](../../../assistant/darwin/MILESTONES.md#milestone-w--the-library-of-files)), 5e (shipped, [Milestone X](../../../assistant/darwin/MILESTONES.md#milestone-x--settings-the-menus-and-every-shortcut)) · **Relates to:** [5n](../ios/v0.4.0/iphone-library-and-settings.md)
