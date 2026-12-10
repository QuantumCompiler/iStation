// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import BusinessR3000A
import SupportMIPS

// `bytes`, `image(of:size:)`, `halt`, `printing` and `storing` are SupportMIPS's, shared with the
// session's tests.

/// A 512 KB BIOS image built in code — never Sony's — with `program` at the reset vector: by default
/// an endless loop.
func makeBIOS(_ program: [UInt32] = halt) -> [UInt8] {
    image(of: program, size: PS1Bus.biosSize)
}

func makeMachine(bios: [UInt8] = makeBIOS(), capturesBIOSPutchar: Bool = false) -> PS1Machine<NoTracer> {
    try! PS1Machine(bios: bios, tracer: NoTracer(), capturesBIOSPutchar: capturesBIOSPutchar)
}

/// Cache control as the BIOS leaves it for an EXE, the last write of psx-spx's flush sequence (RAM, DS,
/// IBLKSZ 4 words, IS1, RDPRI, NOPAD, BGNT, LDSCH): the instruction cache enabled.
let biosCacheControl: UInt32 = 0x1_E988

/// `machine` with cache control as the BIOS leaves it (`biosCacheControl`): for a test whose EXE's
/// timing counts the instruction cache, which is off at power-on.
@discardableResult
func enablingTheInstructionCache<Tracer: R3000ATracer>(_ machine: PS1Machine<Tracer>) -> PS1Machine<Tracer> {
    try! machine.bus.store32(0xFFFE_0130, biosCacheControl)
    return machine
}

/// Where test programs load: the PS-EXE convention.
let programOrigin: UInt32 = 0x8001_0000

/// A PS-EXE of `program`, loaded and started at `programOrigin`.
func makeEXE(_ program: [UInt32]) -> PSEXE {
    PSEXE(pc: programOrigin, destination: programOrigin, text: bytes(program))
}

/// Counts retired instructions.
struct CountingTracer: R3000ATracer {
    static var isEnabled: Bool { true }
    var count = 0
    mutating func retired(_ instruction: RetiredInstruction) { count += 1 }
}
