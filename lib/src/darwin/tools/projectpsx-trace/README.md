# projectpsx-trace — ProjectPSX with trace logging

The permissive reference the Swift PS1 core is ported from, [ProjectPSX](https://github.com/BluestormDNA/ProjectPSX) (MIT, © 2019 Pedro Cortés), pinned at **`f4dc13aea42d`** ("Update Project to .NET 10"), built with iStation's trace logging so its execution can be compared with the Swift console's record for record (v0.0.1 item 3d). Nothing here ships; the clone and every build live in the git-ignored `.build/`.

- **`trace.patch`** — applied to the pinned clone. It adds `ProjectPSX/Core/IStationTrace.cs` (MIT, iStation's own), which writes TraceKit's instruction, full-state and frame records ([reference/trace-formats.md](../../../../documentation/reference/darwin/trace-formats.md)) and the TTY, and small hooks: the instruction just retired, at the end of `CPU.Run()`; the BIOS's putchar, tested as ProjectPSX's own `TTY()` tests it, and expansion 2's DUART, both copied to the TTY file apart from ProjectPSX's log lines — with an EXE, from its entry point on (`IStationTrace.ttyFrom`), so the BIOS's own messages stay out; the BIOS path settable (`BUS.bios`); guest RAM readable (`BUS.Ram`, `ProjectPSX.Bus`); the GPU's VRAM readable (`GPU.Vram`, `ProjectPSX.Gpu`); and "no disc" accepted, so the BIOS can run alone.
- **`host/`** — `ProjectPSXTrace`, a headless console host (MIT): runs a BIOS image, or a BIOS then a PS-EXE, for some frames. A frame record is written at each vertical blank, when ProjectPSX's GPU calls `Render`: guest RAM's checksum and VRAM's (below). There is never a disc, and ProjectPSX can't answer "no disc": its CD has no tracks without a disc image, so with the lid closed a GetID or ReadN would throw. The host opens the CD-ROM's lid instead (`toggleCdRomLid()`), so a BIOS sees an open lid, not an empty closed drive, and its disc checks may take another path than on the other consoles. Both controller slots are empty (`IStationTrace.portsEmpty`), as on the Swift console and the oracle: ProjectPSX always builds a digital pad and a memory card, which would answer the BIOS's polls — and the card is never written. Its JOY_STAT still carries the baud timer in bits 11 and up, which the other two read as 0. The host answers ProjectPSX's waits for console input at once, checks the BIOS's size and `--exe` before anything starts, and exits 0 done, 2 for wrong arguments or an output file it can't write, 3 when ProjectPSX throws while running (keeping what was recorded, and naming the frame, but writing no `--vram-dump`: below), and 4 when, with `--exe` and `--tty`, the EXE never started.
- **`build.sh`** — clones at the pinned commit, applies the patch, builds the host; every output, intermediates included (`host/Directory.Build.props`), lands in `.build/`. An existing clone, an earlier patch applied, is put back to the pin first (a forced checkout restores the files the patch changed, a clean removes the ones it added), so a changed patch applies cleanly; the patch is named by its absolute path, since `.build/` can be a link into another checkout's. **`run.sh`** — runs it.

## VRAM

Each frame record's third field is VRAM's checksum ([reference/trace-formats.md](../../../../documentation/reference/darwin/trace-formats.md)): FNV-1a 64 over its 1 MB, 1024 × 512 halfwords of 1555, each as its 2 little-endian bytes, row by row from (0, 0). ProjectPSX draws into a 32-bit VRAM (`VRAM.Bits`, the array its GPU hands `Render`); its 16-bit copy holds only uploads. So at each frame record `IStationTrace` converts the 32-bit VRAM, pixel by pixel, with ProjectPSX's own `VRAM.GetPixelBGR555` — the conversion its GPU's VRAM-to-CPU reads use — into a 1 MB buffer allocated once, and checksums that. `--vram-dump <file>` writes the same buffer at the last frame record (with `--frames 0`, VRAM at power-on), so two consoles' VRAM can be compared pixel by pixel where a checksum only says they differ. A run ProjectPSX stops with an exception (exit 3) writes no dump, and removes the file it created up front: its last frame record's VRAM isn't the frame asked for, and `istation-run vram-diff` would compare it as if it were; a missing dump is named instead.

ProjectPSX takes the CPU's cache as isolated from power-on until SR is first written, and drops every store until then, an I/O register's included. A BIOS writes SR early; a program built in code that draws must write it first (SR = 0x00400000, BEV alone as at reset), as the oracle's calibration image does. Without it ProjectPSX's VRAM stays empty: the probe image of 2026-11-29, which doesn't write SR, left it empty for 60 frames, where SwanStation drew it.

## The .NET 10 SDK

`brew install --cask dotnet-sdk` (10.0.403) installs it system-wide and asks for your password. Without one — as in the agent's run of 2026-11-07 — the same package, which Homebrew downloads and checks, can be unpacked into `.build/dotnet/`, where `build.sh` and `run.sh` find it:

```sh
PKG=$(ls ~/Library/Caches/Homebrew/downloads/*dotnet-sdk-10.0.403-osx-arm64.pkg)
pkgutil --expand-full "$PKG" /tmp/dotnet-pkg && mkdir -p .build/dotnet
for d in /tmp/dotnet-pkg/*.pkg; do ditto "$d/Payload" .build/dotnet; done
```

## Using it

```sh
./build.sh
./run.sh --bios <image> [--exe <file>] [--frames <n>] [--instructions <trace>] [--full-state-interval <n>] [--frame-trace <trace>] [--tty <file>] [--vram-dump <file>]
```

`run.sh` runs from its own folder, so a relative path is read from there.

The CPU check — the same program on ProjectPSX and the Swift console — is `../istation-run/cpu-check.sh`.

## Your runs (with your own BIOS)

A BIOS dump is yours to supply and to run; it is passed by path and never copied. With `BIOS=/path/to/your/bios.bin`:

1. **The boot**, per instruction and per frame. ProjectPSX's devices run three times faster than its CPU, so its frames are short, and the BIOS's first ones run from slow ROM: on 23 BIOS images, 60 frames held 608,384–625,057 instructions, 15 MB.
   `./run.sh --bios "$BIOS" --frames 60 --instructions /tmp/projectpsx-boot.trace --frame-trace /tmp/projectpsx-boot-frames.trace`
2. **ps1-tests' `cop` and `code-in-io`**, after `../ps1-tests/fetch.sh`, their TTY compared with each test's `psx.log`. **This needs an SCPH-1001 dump**: ProjectPSX side-loads an EXE by patching that BIOS's LoadRunShell at 0xBFC06FF0, which is other code in any other BIOS.
   `./run.sh --bios "$BIOS" --exe ../ps1-tests/.build/tests/cpu/cop/cop.exe --frames 600 --tty /tmp/projectpsx-cop.tty`
   `./run.sh --bios "$BIOS" --exe ../ps1-tests/.build/tests/cpu/code-in-io/code-in-io.exe --frames 600 --tty /tmp/projectpsx-code-in-io.tty`

(`fetch.sh` lists the EXEs' paths inside the release; adjust the two above if they differ. With `--exe`, the TTY file holds what was printed from the EXE's entry point on: the program's output, without the BIOS's. On another BIOS the EXE never starts: the TTY file stays empty and the run exits 4.) `../gate/run.sh` makes these runs, and the other tools', in one go.
