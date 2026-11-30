# Backlog

The work queue, seen one release at a time. This page is the **overview**: what is being built right now, and what each release plans across every application, with every item linked to its ticket. Each application's own index (its `README.md`, linked below) stays the **authority** on its rows, ids, gates and format. This page mirrors it and is updated in the same pass. The [documentation router](../CLAUDE.md) says which application a change belongs to.

## v0.1.0, the release in progress

The branch is `v0.1.0`; the last published release is v0.0.1, merged into `stable`.

**Being built now:** nothing. No item in any queue is marked in progress (🚧).

**Still to build: 2 items.**
- **The Apple apps:** 2, track 8 (8c, 8d). After them comes v0.1.0's gate, which is the user's run: [ROADMAP → v0.1.0](../assistant/darwin/ROADMAP.md#v010--the-first-picture).

Outside the release, no maintenance item is queued.

**Can start today** (nothing gates them): [IST-8c](darwin/v0.1.0/dma-and-timers-in-full.md).

### The build order

Every item planned for this release, across every application, in the order the work has to happen. **Step** 1 waits on no other item of this release, so it can start as soon as anything else it waits on (a maintenance item, say) has shipped; an item in step 2 waits on something in step 1, and so on. Items in the same step can be built side by side. Within a step the rows run in the router's application order (the application others are clients of first), each in its own index's build order.

| Step | Product | # | Item | Status | Waits on |
|---|---|---|---|---|---|
| 1 | The Apple apps | [8c](darwin/v0.1.0/dma-and-timers-in-full.md) | DMA and timers in full | 🟢 | — |
| 2 | The Apple apps | [8d](darwin/v0.1.0/the-boot-against-swanstation.md) | The boot matching SwanStation frame by frame | 🔒 | 8c |

Maintenance items are outside this order: they belong to no release (see [Any time: maintenance](#any-time-maintenance)).

### The Apple apps ([queue](darwin/README.md#v010))

Track 8, the GPU checked against the oracle: 8a, 8b and 6b shipped on 2026-11-29, and with 5g the table's first items emptied. The last two ROADMAP lines without documents were written the same day as 8c and 8d. 8d's one `[user]` question was answered the same day: where psx-spx is silent, the GPU follows SwanStation's recorded behaviour.

| # | Item | Status | Waits on |
|---|---|---|---|
| [8c](darwin/v0.1.0/dma-and-timers-in-full.md) | DMA and timers in full | 🟢 | — |
| [8d](darwin/v0.1.0/the-boot-against-swanstation.md) | The boot matching SwanStation frame by frame | 🔒 | 8c |

### Ties to later releases

None now.

## Any time: maintenance

Maintenance items aren't tied to a release; any one can be picked up by name.

| Product | # | Item | Status | Waits on |
|---|---|---|---|---|
| The Apple apps | — | None queued | — | — |

## Later releases

One row per release, with each track linked. Follow a link to see the items and their gates in that application's queue.

| Release | The Apple apps |
|---|---|
| v0.2.0, PS1 games boot | [Track 5, the app's design; track 6, the narrow interface](darwin/README.md#v020): 11 items, 6c, 6d, 6e and 6h workable |
| v0.3.0, Metal, audio and input | [Tracks 5 and 6; track 7, the DualShock](darwin/README.md#v030): 6 items, 6i and 6j workable |
| v0.4.0, the iOS app | [Track 5 on the iPhone](darwin/README.md#v040): 2 items, in `ios/` |

## The queues

| Folder | Application |
|---|---|
| [`darwin/`](darwin/README.md) | **The Apple apps**, macOS (PS1 and PS2) and iOS (PS1), one Swift codebase; an item or note for one OS sits in its subfolder, `macos/` or `ios/` |

## Keeping this page true

A skill or session that changes an application's index changes this page in the same pass:
- **An item is taken:** its row's Status turns 🚧 here and it joins **Being built now**, named with its application and id and linked to its ticket, in the same pass as its index row and its ticket's header. **Being built now** lists every 🚧 row in every queue, maintenance included, or says "nothing".
- **An item is put back** (the build stopped without shipping): its Status returns to 🟢 or 🔒, and it leaves **Being built now**.
- **An item is added:** its row goes into its release's section here, or into Later releases as a track line, with its Status. An item of the release in progress also joins **The build order** at its step.
- **An item ships:** its row leaves, here and in **The build order**, whose steps are worked out again (an item that waited only on it moves up), and the counts and "can start today" are updated.
- **An item moves:** its row moves.
- **An item is split:** its sub-items replace its row.
- **A gate changes:** the row's "Waits on" changes, and its Status with it (🔒 to 🟢 when its last gate ships); **The build order**'s steps are worked out again.
- **A release ships:** the next release becomes "in progress", and its items make up **The build order**.

Each row's Status here is its index row's Status emoji, and the index stays the authority. This page can only show what the indexes say: an item someone builds without marking it 🚧 looks idle here, so taking an item always marks it.

The docs check catches a stale link, a stale Status, a stale **Being built now** and a build order that is missing an item or puts one at the wrong step (an item waiting on no other item of the release is step 1, and any other is one step after the latest step it waits on). What it cannot judge — the counts, "can start today", a missing row in an application's section or in Later releases — the backlog skills' validation step compares with the indexes.
