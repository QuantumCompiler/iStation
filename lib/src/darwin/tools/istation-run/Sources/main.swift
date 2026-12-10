// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

// istation-run — the Swift PS1 console from the command line, with TraceKit recording.
//
//   istation-run cpu-check-image <out>          the CPU-check program, as a 512 KB image built here
//   istation-run gpu-bench-image <out>          the GPU bench, likewise: a screen of quads every frame
//   istation-run gpu-check-image <out> flat|drawn  a GPU check, likewise: drawn in the first frame, then idle
//   istation-run run --bios <image> [--exe <file>] [--frames <n>] [--instructions <trace>]
//                    [--full-state-interval <n>] [--frame-trace <trace>] [--tty <file>] [--ram-dump <file>]
//                    [--vram-dump <file>] [--trace-from <frame>]
//   istation-run diff <left> <right> [--ignore-cycles] [--min-records <n>]
//   istation-run frames <trace>…                 frame traces side by side: one line per frame
//   istation-run vram-diff <left> <right>        two VRAM dumps compared pixel by pixel
//
// Exit status: 0 done (diff: the traces agree; vram-diff: the dumps are identical), 1 diff found a
// divergence or a trace too short, or vram-diff a pixel that differs, 2 the arguments or a file were
// wrong, 3 run's EXE never started (the BIOS didn't reach its shell) — with a message on stderr.
//
// The BIOS is the caller's — the user's own dump, or an image built in code — and is never copied.

// TraceKit compiles only into personal builds and the builds that ask for it (ADR 0026): without
// PERSONAL_BUILD (a debug build) or TRACEKIT, DataTracing is empty, and this says so first.
#if !(PERSONAL_BUILD || TRACEKIT)
#error("istation-run needs TraceKit, which a release build compiles only with -Xswiftc -DTRACEKIT: swift build -c release -Xswiftc -DTRACEKIT")
#endif

import BusinessPS1
import BusinessR3000A
import DataTracing
import Foundation

/// Something that knows how many instructions it has seen.
protocol Counting: R3000ATracer {
    var count: UInt64 { get }
}

/// Counts instructions, for a run's instructions per second.
struct Counter: Counting {
    static var isEnabled: Bool { true }
    var count: UInt64 = 0

    mutating func retired(_ instruction: RetiredInstruction) { count &+= 1 }
}

/// When a recorder starts writing: from power-on, or from a frame (`--trace-from`), to see a late
/// stretch of a long run without tracing all of it.
final class RecordingStart {
    var on: Bool
    init(on: Bool) { self.on = on }
}

/// Writes TraceKit's instruction records, and a full-state record every `interval` of them.
struct Recorder: Counting {
    static var isEnabled: Bool { true }
    let writer: TraceWriter
    let interval: UInt32
    let start: RecordingStart
    var count: UInt64 = 0
    var sinceFullState: UInt32 = 0
    var failure: (any Error)?

    mutating func retired(_ instruction: RetiredInstruction) {
        count &+= 1
        guard failure == nil, start.on else { return }
        let gpr = UnsafeBufferPointer(start: instruction.gpr, count: 32)
        do {
            try writer.append(InstructionRecord(
                pc: instruction.pc, word: instruction.word, cycles: instruction.cycles,
                registerChecksum: RegisterChecksum.of(gpr: gpr, hi: instruction.hi, lo: instruction.lo,
                                                      sr: instruction.sr, cause: instruction.cause, epc: instruction.epc)
            ))
            guard interval > 0 else { return }
            sinceFullState += 1
            if sinceFullState == interval {
                sinceFullState = 0
                try writer.append(FullStateRecord(cycles: instruction.cycles, pc: instruction.pc, gpr: Array(gpr), hi: instruction.hi,
                                                  lo: instruction.lo, sr: instruction.sr, cause: instruction.cause, epc: instruction.epc))
            }
        } catch {
            failure = error
        }
    }
}

func fail(_ message: String, status: Int32 = 2) -> Never {
    fflush(stdout) // what was printed comes first, apart from the message
    FileHandle.standardError.write(Data(("istation-run: " + message + "\n").utf8))
    exit(status)
}

/// The `--name value` options, each one of `known`: a misspelled one is an error, never ignored.
func options(_ arguments: ArraySlice<String>, known: Set<String>) -> [String: String] {
    var options: [String: String] = [:]
    var rest = arguments
    while let flag = rest.popFirst() {
        guard flag.hasPrefix("--") else { fail("unexpected argument: \(flag)") }
        guard known.contains(String(flag.dropFirst(2))) else { fail("unknown option: \(flag)") }
        if flag == "--ignore-cycles" {
            options[String(flag.dropFirst(2))] = "1"
        } else {
            guard let value = rest.popFirst() else { fail("\(flag) needs a value") }
            options[String(flag.dropFirst(2))] = value
        }
    }
    return options
}

/// A numeric option: its default when absent, and a failure, never a default, when it isn't a whole
/// number of at least 0.
func number<Value: FixedWidthInteger>(_ options: [String: String], _ name: String, default value: Value) -> Value {
    guard let text = options[name] else { return value }
    guard let parsed = Value(text), parsed >= 0 else { fail("--\(name) needs a whole number of at least 0, not \(text)") }
    return parsed
}

func run<Tracer: Counting>(_ options: [String: String], bios: [UInt8], tracer: Tracer, recordingStart: RecordingStart? = nil) throws -> PS1Machine<Tracer> {
    let machine = try PS1Machine(bios: bios, tracer: tracer, capturesBIOSPutchar: options["tty"] != nil)
    if let path = options["exe"] {
        machine.boot(try PSEXE(bytes: Array(try Data(contentsOf: URL(fileURLWithPath: path)))))
    }
    let frames: Int = number(options, "frames", default: 60)
    let traceFrom: Int = number(options, "trace-from", default: 0)
    let frameWriter = try options["frame-trace"].map {
        try TraceWriter(url: URL(fileURLWithPath: $0), header: TraceHeader(granularity: .frame))
    }
    // Only the console's own time counts toward the rate: a frame record's checksums, RAM's 2 MB and
    // VRAM's 1 MB, are the tool's.
    var emulation = Duration.zero
    for frame in 0..<frames {
        if frame == traceFrom { recordingStart?.on = true }
        let start = ContinuousClock.now
        machine.runFrame()
        emulation += ContinuousClock.now - start
        try frameWriter?.append(FrameRecord(
            frame: UInt64(frame),
            ramChecksum: machine.bus.withRAM { ram in var hash = FNV1a64(); hash.add(bytes: ram); return hash.value },
            vramChecksum: machine.bus.gpu.withVRAM(VRAMChecksum.of), audioChecksum: 0
        ))
    }
    try frameWriter?.finish()
    // With an EXE, its TTY starts where it does: the BIOS's own messages aren't the program's output,
    // and an EXE that never started printed nothing.
    if let path = options["tty"] {
        let tty = options["exe"] == nil ? machine.tty : machine.bootIsPending ? "" : machine.ttySinceEXE
        try Data(tty.utf8).write(to: URL(fileURLWithPath: path))
    }
    if let path = options["ram-dump"] { try machine.bus.withRAM { Data($0) }.write(to: URL(fileURLWithPath: path)) }
    if let path = options["vram-dump"] { try machine.bus.gpu.withVRAM(vramDump).write(to: URL(fileURLWithPath: path)) }
    let instructions = machine.cpu.tracer.count
    let seconds = Double(emulation.components.seconds) + Double(emulation.components.attoseconds) / 1e18
    let rate = seconds > 0 ? Double(instructions) / seconds / 1e6 : 0
    FileHandle.standardError.write(Data("[istation-run] \(frames) frames, \(instructions) instructions, \(machine.cpu.cycles) CPU cycles, \(machine.cycles) system cycles, \(String(format: "%.3f", seconds)) s emulating, \(Int(rate.rounded())) M instructions/s\n".utf8))
    return machine
}

/// An EXE given to `run` never started: the BIOS didn't reach its shell in the frames run.
func neverStarted(_ options: [String: String]) -> Never {
    fail("the EXE never started: the BIOS didn't reach its shell in \(options["frames"] ?? "60") frames", status: 3)
}

/// VRAM's 1 MB as a dump holds it: its 1024 × 512 halfwords row by row from (0, 0), each little-endian,
/// as `--ram-dump` writes RAM's bytes — and as the frame record's checksum reads them.
func vramDump(_ vram: UnsafeBufferPointer<UInt16>) -> Data {
    var bytes = [UInt8]()
    bytes.reserveCapacity(vram.count * 2)
    for halfword in vram {
        bytes.append(UInt8(truncatingIfNeeded: halfword))
        bytes.append(UInt8(truncatingIfNeeded: halfword >> 8))
    }
    return Data(bytes)
}

/// A VRAM dump's halfwords, read back; a file of any size but VRAM's 1 MB is refused (exit 2).
func readVRAMDump(_ path: String) throws -> [UInt16] {
    let bytes = [UInt8](try Data(contentsOf: URL(fileURLWithPath: path)))
    guard bytes.count == VRAMChecksum.halfwords * 2 else {
        fail("\(path) is \(bytes.count) bytes, not a VRAM dump's \(VRAMChecksum.halfwords * 2)")
    }
    return (0..<VRAMChecksum.halfwords).map { UInt16(bytes[2 * $0]) | UInt16(bytes[2 * $0 + 1]) << 8 }
}

/// Records in a trace, streamed: a boot's trace runs to gigabytes.
func count(_ path: String) throws -> Int {
    let reader = try TraceReader(url: URL(fileURLWithPath: path))
    var count = 0
    while try reader.next() != nil { count += 1 }
    return count
}

let arguments = CommandLine.arguments.dropFirst()
do {
    switch arguments.first {
    case "cpu-check-image":
        guard let path = arguments.dropFirst().first else { fail("usage: istation-run cpu-check-image <out>") }
        try Data(CPUCheck.image).write(to: URL(fileURLWithPath: path))

    case "gpu-bench-image":
        guard let path = arguments.dropFirst().first else { fail("usage: istation-run gpu-bench-image <out>") }
        try Data(GPUBench.image).write(to: URL(fileURLWithPath: path))

    case "gpu-check-image":
        let rest = Array(arguments.dropFirst())
        let names = GPUCheck.Program.allCases.map(\.rawValue).joined(separator: "|")
        guard rest.count == 2, let program = GPUCheck.Program(rawValue: rest[1]) else { fail("usage: istation-run gpu-check-image <out> \(names)") }
        try Data(GPUCheck.image(program)).write(to: URL(fileURLWithPath: rest[0]))

    case "run":
        let options = options(arguments.dropFirst(), known: ["bios", "exe", "frames", "instructions", "full-state-interval", "frame-trace", "tty", "ram-dump", "vram-dump", "trace-from"])
        guard let biosPath = options["bios"] else { fail("usage: istation-run run --bios <image> …") }
        let bios = Array(try Data(contentsOf: URL(fileURLWithPath: biosPath)))
        if let path = options["instructions"] {
            let interval: UInt32 = number(options, "full-state-interval", default: 0)
            let writer = try TraceWriter(url: URL(fileURLWithPath: path), header: TraceHeader(granularity: .instruction, fullStateInterval: interval))
            let start = RecordingStart(on: number(options, "trace-from", default: 0) == 0)
            let machine = try run(options, bios: bios, tracer: Recorder(writer: writer, interval: interval, start: start), recordingStart: start)
            if let failure = machine.cpu.tracer.failure { throw failure }
            try writer.finish()
            if machine.bootIsPending { neverStarted(options) }
        } else {
            if try run(options, bios: bios, tracer: Counter()).bootIsPending { neverStarted(options) }
        }

    case "diff":
        let rest = Array(arguments.dropFirst())
        guard rest.count >= 2 else { fail("usage: istation-run diff <left> <right> [--ignore-cycles] [--min-records <n>]") }
        let flags = options(rest.dropFirst(2), known: ["ignore-cycles", "min-records"])
        let ignoringCycles = flags["ignore-cycles"] != nil
        let minimum: Int = number(flags, "min-records", default: 0)
        let left = try count(rest[0]), right = try count(rest[1])
        // Agreeing to the shorter trace's end proves nothing if it barely started.
        if min(left, right) < minimum {
            print("too short: \(left) and \(right) records, fewer than \(minimum)")
            exit(1)
        }
        if let divergence = try TraceDiff.firstDivergence(URL(fileURLWithPath: rest[0]), URL(fileURLWithPath: rest[1]), ignoringCycles: ignoringCycles) {
            let end = divergence.index == min(left, right) && left != right
            print("\(end ? "agree to the shorter's end" : "first divergence") at record \(divergence.index) of \(left) and \(right): \(divergence.fields.joined(separator: ", "))")
            print("  left:  \(divergence.left.map { "\($0)" } ?? "—")")
            print("  right: \(divergence.right.map { "\($0)" } ?? "—")")
            exit(end ? 0 : 1)
        }
        print("identical: \(left) records")

    case "frames":
        // One line per frame: its number, each trace's RAM checksum in hex, then each trace's VRAM
        // checksum in the same order, so like sits beside like and the RAM columns stay where they were.
        // "-" past a trace's end, "?" where it can't be read (each named on stderr), so one bad trace
        // never hides the others.
        let paths = Array(arguments.dropFirst())
        guard !paths.isEmpty else { fail("usage: istation-run frames <trace>…") }
        var unreadable = false
        func unreadableTrace(_ path: String, _ why: Any) -> TraceReader? {
            FileHandle.standardError.write(Data("istation-run: \(path) can't be read: \(why)\n".utf8))
            unreadable = true
            return nil
        }
        var readers: [TraceReader?] = paths.map { path in
            do { return try TraceReader(url: URL(fileURLWithPath: path)) } catch { return unreadableTrace(path, error) }
        }
        var ended = [Bool](repeating: false, count: paths.count)
        let names = paths.map { URL(fileURLWithPath: $0).lastPathComponent }
        print((["frame"] + names.map { "RAM \($0)" } + names.map { "VRAM \($0)" }).joined(separator: "\t"))
        var frame = 0
        while true {
            var ram: [String] = [], vram: [String] = []
            func column(_ both: String) {
                ram.append(both)
                vram.append(both)
            }
            for index in paths.indices {
                guard let reader = readers[index] else { column("?"); continue }
                guard !ended[index] else { column("-"); continue }
                do {
                    switch try reader.next() {
                    case .frame(let record)?:
                        ram.append(String(format: "%016llx", record.ramChecksum))
                        vram.append(String(format: "%016llx", record.vramChecksum))
                    case nil:
                        ended[index] = true
                        column("-")
                    case let other?:
                        readers[index] = unreadableTrace(paths[index], "not a frame trace: \(other)")
                        column("?")
                    }
                } catch {
                    readers[index] = unreadableTrace(paths[index], error)
                    column("?")
                }
            }
            if ram.allSatisfy({ $0 == "-" || $0 == "?" }) { break }
            print(([String(frame)] + ram + vram).joined(separator: "\t"))
            frame += 1
        }
        if unreadable { exit(2) }

    case "vram-diff":
        // How many pixels differ, the first in row-major order with both values, and the rectangle
        // bounding them all; or "identical".
        let rest = Array(arguments.dropFirst())
        guard rest.count == 2 else { fail("usage: istation-run vram-diff <left> <right>") }
        let left = try readVRAMDump(rest[0]), right = try readVRAMDump(rest[1])
        var differing = 0, first: Int?
        var (minX, minY, maxX, maxY) = (Int.max, Int.max, Int.min, Int.min)
        for index in left.indices where left[index] != right[index] {
            differing += 1
            if first == nil { first = index }
            let x = index & 0x3FF, y = index >> 10
            (minX, minY, maxX, maxY) = (min(minX, x), min(minY, y), max(maxX, x), max(maxY, y))
        }
        guard let first else {
            print("identical")
            break
        }
        let hex = { (pixel: UInt16) in String(format: "0x%04X", pixel) }
        print("\(differing) \(differing == 1 ? "pixel differs" : "pixels differ"), the first at x \(first & 0x3FF), y \(first >> 10): left \(hex(left[first])), right \(hex(right[first]))")
        print("  all within x \(minX)-\(maxX), y \(minY)-\(maxY) (\(maxX - minX + 1) x \(maxY - minY + 1))")
        exit(1)

    default:
        fail("usage: istation-run cpu-check-image <out> | gpu-bench-image <out> | gpu-check-image <out> flat|drawn | run --bios <image> … | diff <left> <right> [--ignore-cycles] [--min-records <n>] | frames <trace>… | vram-diff <left> <right>")
    }
} catch {
    fail("\(error)")
}
