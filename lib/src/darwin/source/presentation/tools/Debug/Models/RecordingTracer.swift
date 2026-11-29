// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessR3000A
import DataTracing

/// When a recording's instruction trace starts writing: from power-on, or from the frame the form
/// names (`--trace-from`). The recording turns it on between frames; its tracer, which the console holds
/// as a copy, reads it through this one shared reference.
final class RecordingStart {
    /// Whether the tracer writes what it sees. Read once an instruction, so its exclusivity checks are
    /// off, as every stored property on the per-instruction path is (ADR 0015 §4).
    @exclusivity(unchecked) var isOn: Bool

    /// A start that is on already, or waits for its frame.
    init(isOn: Bool) {
        self.isOn = isOn
    }
}

/// The R3000A tracer a recording's console runs with: it counts every instruction retired, for the
/// report, and — given a writer, once its start is on — writes each as TraceKit's instruction record,
/// with a full-state record after every `interval` of them, exactly as `istation-run run`'s `Recorder`
/// does, so the app's traces and the tool's agree record for record.
///
/// Why it is here: the shipped app needs one, and until now the only tracer writing TraceKit's records
/// lived in test support (`SupportR3000ATrace`'s `TraceKitTracer`) and in `istation-run`, which a shipped
/// module can import neither of. It needs both the core's tracer protocol (`BusinessR3000A`) and TraceKit
/// (`DataTracing`): no module below Presentation may join the two without a new edge — the core never
/// imports TraceKit, and `session`, in `PS1Core`, would carry it into the App Store build — and this
/// module, the one that records, may import both. The session constructs and runs the console it
/// traces, handed this tracer through `TraceWriting`, its `ConsoleRecorder` (ADR 0024). Personal builds
/// only (ADR 0026). iStation's own code.
struct RecordingTracer: R3000ATracer {
    static var isEnabled: Bool { true }

    /// Where instruction records go; nil for a recording without an instruction trace, which only counts.
    let writer: TraceWriter?
    /// A full-state record after every this many instruction records; 0 for none.
    let interval: UInt32
    /// Whether to write yet.
    let start: RecordingStart
    /// Instructions retired since power-on, written or not.
    private(set) var count: UInt64 = 0
    /// Instruction records since the last full state.
    private var sinceFullState: UInt32 = 0
    /// The first write that failed: tracing stops there, since `retired` can't throw.
    private(set) var failure: (any Error)?

    /// A tracer writing through `writer`, a full state every `interval` records, once `start` is on.
    init(writer: TraceWriter?, interval: UInt32, start: RecordingStart) {
        self.writer = writer
        self.interval = interval
        self.start = start
    }

    mutating func retired(_ instruction: RetiredInstruction) {
        count &+= 1
        guard let writer, failure == nil, start.isOn else { return }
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
                try writer.append(FullStateRecord(
                    cycles: instruction.cycles, pc: instruction.pc, gpr: Array(gpr), hi: instruction.hi,
                    lo: instruction.lo, sr: instruction.sr, cause: instruction.cause, epc: instruction.epc
                ))
            }
        } catch {
            failure = error
        }
    }
}
#endif
