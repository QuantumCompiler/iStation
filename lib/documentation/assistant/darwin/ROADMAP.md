# iStation — Roadmap

How we work: features are discussed in chat, written up here (and in [SPEC.md](SPEC.md)), given their own Jira issue when specced, built straight from that issue's description, and recorded in [MILESTONES.md](MILESTONES.md). The work queue is Jira, the space `IST`, and only Jira ([`backlog/README.md`](../../backlog/README.md); the user's call, 2026-12-10): a pending item is named here by its Jira key, and this file carries no status, gate or build order of pending items.

**Version scheme:** one version per phase (the user's call, 2026-10-31), re-planned 2026-11-07 with the App Store brief — v0.0.1 JIT verified, both build routines, the R3000A boots the BIOS; v0.1.0 the first picture; v0.2.0 PS1 games boot; v0.3.0 Metal, audio and input; v0.4.0 the iOS app; v0.5.0 the multi-system foundation (added 2026-12-10, the user's call); v1.0.0 the PS1 release on the App Stores; v2.x PS2; patches `v0.x.y` between. Each release is built on its own branch and merged into `stable`, tagged, when its epic in Jira has nothing left to do (v0.2.0 is [IST-1](https://quantumcompiler.atlassian.net/browse/IST-1), v0.3.0 [IST-2](https://quantumcompiler.atlassian.net/browse/IST-2), v0.4.0 [IST-3](https://quantumcompiler.atlassian.net/browse/IST-3); upkeep sits under the maintenance epic [IST-23](https://quantumcompiler.atlassian.net/browse/IST-23)). No dates: this is a personal project.

**Re-planned 2026-11-07.** The user re-envisioned iStation twice that day: first as Swift ports of GPL emulators (track 2, cancelled), then — the plan that stands — as two App Store-eligible apps ported from permissively licensed references, with GPL emulators as black-box oracles ([SPEC.md](SPEC.md), [ADR 0013](../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md), [Milestone D](MILESTONES.md#milestone-d--the-app-store-re-vision)). The library app and its launcher are retired (the user's call), and with them the launcher roadmap, the first-boot gate (1a), A1 and the Maintenance items M1 and M2.

---

## In progress

### v0.1.0 — The first picture

- [x] The GPU and its software rasterizer, ported from ProjectPSX (8a, from 6b's split: [Milestone AA](MILESTONES.md#milestone-aa--the-gpu-and-its-software-rasterizer))
- [x] DMA and timers in full (8c: [Milestone AE](MILESTONES.md#milestone-ae--dma-and-timers-in-full))
- [x] The narrow core interface ([ADR 0015](../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §5) and EmuKit's Metal presentation of frames: booting a PS-EXE, the BIOS's shell and personal-build debug values (6a, shipped: [Milestone T](MILESTONES.md#milestone-t--the-narrow-interface-boot-the-shell-and-debug-values)), the picture and VRAM (6b, shipped: [Milestone AC](MILESTONES.md#milestone-ac--the-picture-and-frameview))
- [x] Per-frame VRAM recorded from SwanStation and compared (8b, from 6b's split: [Milestone AB](MILESTONES.md#milestone-ab--vram-against-swanstation))
- [x] The boot's guest RAM matching SwanStation's frame by frame, moved from v0.0.1's gate (the user's call, 2026-11-14): 8d, [Milestone AF](MILESTONES.md#milestone-af--the-boot-against-swanstation), each divergence left listed with its cause
- [x] The app's design, its Today parts ([`design/darwin/`](../../design/darwin/README.md), 2026-11-21; BIOS and game import moved here from v0.2.0, the user's call, 2026-11-21): the design's tokens in `styles` (5a, shipped: [Milestone S](MILESTONES.md#milestone-s--the-designs-tokens-in-styles)), the console session and the player (5b, shipped: [Milestone U](MILESTONES.md#milestone-u--the-console-session-and-the-player)), first run and the BIOS (5c, shipped: [Milestone V](MILESTONES.md#milestone-v--first-run-and-the-bios)), the library of files with PS-EXEs that play (5d, shipped: [Milestone W](MILESTONES.md#milestone-w--the-library-of-files)), Settings and the other windows (5e, shipped: [Milestone X](MILESTONES.md#milestone-x--settings-the-menus-and-every-shortcut)), the personal build's Tools (5f, shipped: [Milestone Y](MILESTONES.md#milestone-y--the-personal-builds-tools-and-debug-drawer)), the picture on screen (5g, shipped: [Milestone AD](MILESTONES.md#milestone-ad--the-picture-on-screen))
- [x] Gate: the BIOS's shell and a homebrew PS-EXE draw in the macOS app, VRAM matching SwanStation's frame by frame up to the sound chip's divergence. *Restated 2026-11-30 (the user's call): it read "VRAM matching SwanStation's frame by frame"; after 8d, VRAM matches from frame 0 to frames 201–255 on each of the user's 23 BIOS images, and the differences that follow come from the stubbed SPU, out of v0.1.0's scope until v0.3.0 ([Milestone AF](MILESTONES.md#milestone-af--the-boot-against-swanstation)). The drawing in the macOS app was the user's live check: on 2026-12-10 the user ran iStation Personal, which took their BIOS and drew its shell, and played a homebrew PS-EXE from ps1-tests, which drew too.*

## Shipped

### v0.0.1 — JIT verified, both build routines, the R3000A boots the BIOS

The brief's first three tasks: prove JIT works under the App Store routine, lay down the packages and both apps with both build routines, then the PS1 milestone — the R3000A interpreter, the memory map and the BIOS boot, reaching the shell, passing ps1-tests' CPU tests up to known gaps and agreeing with ProjectPSX instruction by instruction. The boot's guest RAM matching SwanStation's frame by frame moved to v0.1.0 (the user's call, 2026-11-14).

- [x] **The scaffold compiles** and **the tests are green** ([Milestone A](MILESTONES.md#milestone-a--the-construction))
- [x] **Provenance headers and notices** — SPDX headers, provenance lines, the acknowledgements list and the root licence, with a check ([Milestone H](MILESTONES.md#milestone-h--provenance-headers-and-notices))
- [x] **JIT under the App Store routine** — a sandboxed `allow-jit` macOS app that maps one `MAP_JIT` region and runs code it wrote ([Milestone E](MILESTONES.md#milestone-e--jit-under-the-app-store-routine))
- [x] **The skeleton and both build routines** — the packages, the macOS and iOS apps, App Store and personal routines; the library app removed ([Milestone F](MILESTONES.md#milestone-f--the-skeleton-and-both-build-routines))
- [x] **TraceKit** — the trace format and the first divergence between two traces ([Milestone G](MILESTONES.md#milestone-g--tracekit))
- [x] **The reference and the oracle** — ProjectPSX with trace logging; SwanStation unmodified, recorded from outside ([Milestone K](MILESTONES.md#milestone-k--the-reference-and-the-oracle))
- [x] **The R3000A interpreter** — ported from ProjectPSX, generic over its bus ([Milestone I](MILESTONES.md#milestone-i--the-r3000a-interpreter))
- [x] **The PS1 console** — memory map, interrupt controller, timers, DMA and the devices the BIOS needs ([Milestone J](MILESTONES.md#milestone-j--the-ps1-console))
- [x] **Gate: the BIOS boots** — the BIOS reaches its shell on the user's 23 BIOS images, ps1-tests' CPU tests pass up to known gaps, and ProjectPSX agrees instruction by instruction ([Milestone L](MILESTONES.md#milestone-l--the-bios-boots))

Then the repository takes the layout and procedure of the user's Apogee repository, adapted for iStation (the user's call, 2026-11-14):

- [x] **Documentation by kind, then platform** — `lib/documentation/{assistant,backlog,adrs,reference}/darwin/`, the router and the validator ([Milestone M](MILESTONES.md#milestone-m--documentation-by-kind-then-platform))
- [x] **The code under `lib/src/darwin/`** — the package, the apps, the Xcode project, the scripts and the tools ([Milestone N](MILESTONES.md#milestone-n--the-code-under-libsrcdarwin))
- [x] **The release in `lib/release/VERSION`** — one file names the release, the apps follow it, a check guards it ([Milestone O](MILESTONES.md#milestone-o--the-release-in-libreleaseversion))
- [x] **One build path and a pipeline per app** — `cicd.sh`, `changed.sh`, `pr-ci.sh` and `darwin.yml` ([Milestone P](MILESTONES.md#milestone-p--one-build-path-and-a-pipeline-per-app))
- [x] **Superpowers inside the lifecycle, and application-aware skills** — `.claude/settings.json`, the mapping in CLAUDE.md, the "Which application?" ladder ([Milestone Q](MILESTONES.md#milestone-q--superpowers-inside-the-lifecycle-and-application-aware-skills))
- [x] **Development runs on the personal channel** — personal builds get their own identity, "iStation Personal" ([Milestone R](MILESTONES.md#milestone-r--development-on-the-personal-channel))

## Planned

### v0.2.0 — PS1 games boot

- [ ] The CD-ROM drive and disc images, its timing fixed against psx-spx, test suites and SwanStation's recorded behaviour (ProjectPSX's known weak spot): its issue is [IST-11](https://quantumcompiler.atlassian.net/browse/IST-11) (6d); playing discs ([IST-14](https://quantumcompiler.atlassian.net/browse/IST-14) (5i))
- [ ] The GTE, SPU and MDEC (MDEC timing fixed the same way); the SPU's issue is [IST-16](https://quantumcompiler.atlassian.net/browse/IST-16) (6i)
- [ ] Pads and memory cards, through the GameController framework: pads on both ports, Bluetooth or USB ([IST-19](https://quantumcompiler.atlassian.net/browse/IST-19) (6e)), Controllers ([IST-21](https://quantumcompiler.atlassian.net/browse/IST-21) (5j)), memory cards ([IST-22](https://quantumcompiler.atlassian.net/browse/IST-22) (6f), [IST-5](https://quantumcompiler.atlassian.net/browse/IST-5) (5k))
- [ ] Discs read in the library: the readers in a product ([IST-6](https://quantumcompiler.atlassian.net/browse/IST-6) (6c)), console, serial and PS2 refused ([IST-8](https://quantumcompiler.atlassian.net/browse/IST-8) (5h)). BIOS and game import through the file picker moved to v0.1.0 (5c, 5d; the user's call, 2026-11-21)
- [ ] Save states, versioned ([ADR 0026](../../adrs/darwin/two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md) §5): [IST-7](https://quantumcompiler.atlassian.net/browse/IST-7) (6g), [IST-10](https://quantumcompiler.atlassian.net/browse/IST-10) (5l)
- [ ] The video standard, PAL or NTSC, paced and shown ([IST-13](https://quantumcompiler.atlassian.net/browse/IST-13) (6h))
- [ ] The session runs any core, through one protocol at the frame boundary, ahead of the narrow-interface items ([IST-25](https://quantumcompiler.atlassian.net/browse/IST-25); the multi-system spike, 2026-12-10)
- [ ] Gate: a PS1 game the user owns boots and plays in the macOS app (the user's run)

### v0.3.0 — Metal, audio and input

- [ ] A Metal renderer, checked against the software rasterizer; choosing it ([IST-4](https://quantumcompiler.atlassian.net/browse/IST-4) (6j))
- [ ] Audio through Core Audio / AVAudioEngine ([IST-16](https://quantumcompiler.atlassian.net/browse/IST-16) (6i)), Settings › Audio ([IST-18](https://quantumcompiler.atlassian.net/browse/IST-18) (5m))
- [ ] The DualShock, from the controller spike of 2026-11-22 (a DualSense over Bluetooth worked under the App Store sandbox with no new entitlement): the analog pad ([IST-9](https://quantumcompiler.atlassian.net/browse/IST-9) (7a)), rumble ([IST-12](https://quantumcompiler.atlassian.net/browse/IST-12) (7b)), and per-port settings with player 2 ([IST-15](https://quantumcompiler.atlassian.net/browse/IST-15) (7c))
- [ ] Gate: PS1 games run at full speed on Apple Silicon with Metal, sound and a controller

### v0.4.0 — The iOS app

- [ ] The iOS app target playing PS1, interpreter only: first run, library and settings ([IST-17](https://quantumcompiler.atlassian.net/browse/IST-17) (5n)), the player ([IST-20](https://quantumcompiler.atlassian.net/browse/IST-20) (5o))
- [ ] Gate: a PS1 game plays on an iPhone or iPad

### v0.5.0 — The multi-system foundation

From the multi-system spike of 2026-12-10 (the user's calls the same day: a staged multi-system product, Swift ports only, systems with no permissive reference reverse engineered from documentation and black-box observation; [SPEC](SPEC.md#systems-beyond-the-playstation)). Its story is told in the release's epic, [IST-24](https://quantumcompiler.atlassian.net/browse/IST-24).

- [ ] The core seam: the system registry ([IST-26](https://quantumcompiler.atlassian.net/browse/IST-26)), Presentation names no console module ([IST-27](https://quantumcompiler.atlassian.net/browse/IST-27))
- [ ] Settings in layers — global, system, game ([IST-28](https://quantumcompiler.atlassian.net/browse/IST-28)) — and controller profiles per system ([IST-29](https://quantumcompiler.atlassian.net/browse/IST-29))
- [ ] The library by system: a system on each record ([IST-30](https://quantumcompiler.atlassian.net/browse/IST-30)), a games folder scanned by system ([IST-31](https://quantumcompiler.atlassian.net/browse/IST-31)), `gamelist.xml` read ([IST-32](https://quantumcompiler.atlassian.net/browse/IST-32)), the artwork cache ([IST-33](https://quantumcompiler.atlassian.net/browse/IST-33)), CHD disc images ([IST-34](https://quantumcompiler.atlassian.net/browse/IST-34))
- [ ] The controller-first frontend: its design ([IST-35](https://quantumcompiler.atlassian.net/browse/IST-35)), focus navigation ([IST-36](https://quantumcompiler.atlassian.net/browse/IST-36)), the system carousel and the game list ([IST-37](https://quantumcompiler.atlassian.net/browse/IST-37)), the in-game overlay ([IST-38](https://quantumcompiler.atlassian.net/browse/IST-38)), firmware status across systems ([IST-39](https://quantumcompiler.atlassian.net/browse/IST-39))
- [ ] The picture chain ([IST-40](https://quantumcompiler.atlassian.net/browse/IST-40)), CRT and LCD shaders of our own ([IST-41](https://quantumcompiler.atlassian.net/browse/IST-41)), bezels the user supplies ([IST-42](https://quantumcompiler.atlassian.net/browse/IST-42))
- [ ] Nintendo cores, ported to Swift: the Game Boy spike ([IST-43](https://quantumcompiler.atlassian.net/browse/IST-43)) and core ([IST-44](https://quantumcompiler.atlassian.net/browse/IST-44)), the NES ([IST-45](https://quantumcompiler.atlassian.net/browse/IST-45)), the SNES ([IST-46](https://quantumcompiler.atlassian.net/browse/IST-46)), the Game Boy Advance ([IST-47](https://quantumcompiler.atlassian.net/browse/IST-47)); spikes for the Nintendo DS ([IST-48](https://quantumcompiler.atlassian.net/browse/IST-48)) and an interpreted Nintendo 64 on an iPhone ([IST-49](https://quantumcompiler.atlassian.net/browse/IST-49))
- [ ] Systems with no usable reference, each a report first: Xenia on Apple Silicon for the Xbox 360 ([IST-50](https://quantumcompiler.atlassian.net/browse/IST-50)); from documentation, the PSP ([IST-51](https://quantumcompiler.atlassian.net/browse/IST-51)), the Wii ([IST-52](https://quantumcompiler.atlassian.net/browse/IST-52)), the original Xbox ([IST-53](https://quantumcompiler.atlassian.net/browse/IST-53)), the PS3 ([IST-54](https://quantumcompiler.atlassian.net/browse/IST-54)) and the PS Vita ([IST-55](https://quantumcompiler.atlassian.net/browse/IST-55))
- [ ] Compliance: the provenance checks cover every new reference and shader ([IST-56](https://quantumcompiler.atlassian.net/browse/IST-56)); guideline 4.7 checked per system ([IST-57](https://quantumcompiler.atlassian.net/browse/IST-57))

### v1.0.0 — Release: PS1 on the App Stores

- [ ] The acknowledgements screen in both apps, from the acknowledgements list (`lib/src/darwin/apps/Acknowledgements.json`, Milestone H)
- [ ] Check App Review Guidelines section 4.7 for iOS and for the Mac App Store
- [ ] Remove Sony logos and run a trademark check on "iStation"
- [ ] App Store Connect, signing and submission (the user's)
- [ ] Gate: both apps pass App Review

### v2.x — PS2

- [ ] A spike first: Play! built natively for arm64 with debug symbols and mapped with Revula; Play-Dependencies audited (unrarsrc and Windows-only libraries out); PCSX2 built unmodified as the oracle; 3a's JIT result applied
- [ ] The EE (R5900 with its 128-bit MMI instructions and FPU) and IOP (the Swift R3000A) interpreters, through Play!'s HLE BIOS
- [ ] Gate: a homebrew ELF runs through the HLE BIOS, its output and post-boot guest trace matching PCSX2
- [ ] Later: the VUs and the GS (their own trace formats), then a code generator modelled on Play--CodeGen's AArch64 backend — macOS only, one `MAP_JIT` region

## Architecture

- [x] **Provenance headers and notices** — gates the first ported module ([Milestone H](MILESTONES.md#milestone-h--provenance-headers-and-notices))
- [x] **Brought up to the project-construction spec, 2026-11-29** (the user's call): every backlog item a ticket (`IST-<id>`, its header restating its index row), the [backlog overview](../../backlog/README.md) with Being built now and the build order, an item taken marked in three places, the 13 skills to their contracts, and `lib/scripts/validate_docs.py` checking ticket headers and the overview
- [x] **The work queue moved to Jira** (space `IST`, the user's call, 2026-12-10): the 19 pending items migrated as [IST-4](https://quantumcompiler.atlassian.net/browse/IST-4)…[IST-22](https://quantumcompiler.atlassian.net/browse/IST-22) under the release epics IST-1/2/3 and the maintenance epic IST-23, the markdown tickets, indexes and overview deleted (the old id is each issue's `backlog-<old-id>` label), and the docs, the 13 lifecycle skills and the validator repointed; brought up to the project-construction spec, 2026-12-10 ([the queue page](../../backlog/README.md))

## Maintenance

- [x] **The real-clock session test** measured the debug interpreter, not the pace. In `swift test`'s build a frame of its BIOS cost 41.5 ms of the 16.7 ms it is given, so 48 burners failed its floor 5 of 5, and an unpaced loop passed its ceiling. It now runs a BIOS idling in ROM, whose frame costs 0.6 ms with M4's cores, keeps its ceiling, drops its floor, and has a loaded twin as the fixture (M3, shipped: [Milestone Z](MILESTONES.md#milestone-z--the-personal-builds-speed-and-the-real-clock-test)).

- [x] **The personal build's frame rate.** Every module compiled at `-Onone`, so the macOS personal app ran a console looping in RAM at 18 frames a second, 10–11 M instructions a second. The cores now compile at `-O` in every build ([ADR 0027](../../adrs/darwin/the-cores-are-optimized-in-every-build.md), the user's call, 2026-11-29), and the app runs that console at 60 and 34 M (M4, shipped: [Milestone Z](MILESTONES.md#milestone-z--the-personal-builds-speed-and-the-real-clock-test)).

M1 and M2 were the library app's, and retired with it.

## Decisions needed

Each `[user]`:

- **If JIT fails under the App Sandbox (3a), how does the PS2 reach the Mac App Store** — interpreter only, or outside the store? Blocks v2.x. (2026-11-07) *Not raised yet: 3a's run (1) passed on macOS 27.0.1, ad-hoc signed ([Milestone E](MILESTONES.md#milestone-e--jit-under-the-app-store-routine)); it stays open until your runs (2) and (3) in `lib/src/darwin/tools/jit-probe/README.md`.*
- **The look of the 10-foot view** ([IST-35](https://quantumcompiler.atlassian.net/browse/IST-35)), **a device run for the N64 measurement** ([IST-49](https://quantumcompiler.atlassian.net/browse/IST-49)) and **whether systems of uncertain App Review status are withheld from App Store builds** ([IST-57](https://quantumcompiler.atlassian.net/browse/IST-57)). (2026-12-10)
- **A PS1 high-level-emulated BIOS**, written from documentation (never from OpenBIOS), so App Store users need no BIOS dump? Unscheduled. (2026-11-07)

## Ideas

- Pick a Swift formatter/linter (`swift format` ships with the toolchain) and add it to the checklist and CI.

## Non-goals

See [SPEC.md → Non-goals](SPEC.md#non-goals).
