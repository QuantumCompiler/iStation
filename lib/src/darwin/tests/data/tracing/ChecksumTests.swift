// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD || TRACEKIT
import DataTracing
import Testing

/// FNV-1a 64's published test vectors, and the register checksum's order and VRAM's, computed
/// independently.
@Suite struct ChecksumTests {
    @Test func fnv1a64MatchesItsPublishedVectors() {
        func of(_ text: String) -> UInt64 {
            var checksum = FNV1a64()
            checksum.add(bytes: Array(text.utf8))
            return checksum.value
        }
        #expect(of("") == 0xCBF2_9CE4_8422_2325)
        #expect(of("a") == 0xAF63_DC4C_8601_EC8C)
        #expect(of("foobar") == 0x8594_4171_F739_67E8)
    }

    @Test func theRegisterChecksumCoversThirtySevenWordsInOrder() {
        #expect(RegisterChecksum.of(gpr: Array(repeating: 0, count: 32), hi: 0, lo: 0, sr: 0, cause: 0, epc: 0) == 0x63DF_F573_DC19_F335)
        #expect(RegisterChecksum.of(gpr: Array(0..<32), hi: 0xAAAA_5555, lo: 0x1234_5678, sr: 0x1000_0000, cause: 0x20, epc: 0xBFC0_0180)
            == 0x96DB_4701_0582_CEA9)
    }

    // MARK: VRAM's checksum (8b)

    /// FNV-1a 64 written out here over bytes, apart from `FNV1a64`, so the VRAM checksum is held to the
    /// reference's definition, not to itself.
    private func referenceFNV(_ bytes: [UInt8]) -> UInt64 {
        bytes.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 }
    }

    /// A VRAM of 1024 × 512 halfwords, row by row, each `pixel(x, y)`.
    private func vram(_ pixel: (Int, Int) -> UInt16) -> [UInt16] {
        (0..<512).flatMap { y in (0..<1024).map { x in pixel(x, y) } }
    }

    /// A halfword whose two bytes differ almost everywhere, so a swapped byte order or a transposed
    /// row changes the checksum.
    private func pattern(_ x: Int, _ y: Int) -> UInt16 { UInt16(truncatingIfNeeded: (y * 1024 + x) * 40503) }

    @Test func aHalfwordIsHashedAsItsTwoLittleEndianBytes() {
        var checksum = FNV1a64()
        [UInt16(0x1234)].withUnsafeBufferPointer { checksum.add(halfwords: $0) }
        #expect(checksum.value == referenceFNV([0x34, 0x12]))
        #expect(checksum.value == 0x07EE_9E07_B4B1_C883)
    }

    @Test func theVRAMChecksumOfAZeroedVRAM() {
        let zeroed = vram { _, _ in 0 }
        #expect(zeroed.count == VRAMChecksum.halfwords)
        let checksum = zeroed.withUnsafeBufferPointer(VRAMChecksum.of)
        // Worked out apart from Swift (Python's FNV-1a over 1,048,576 zero bytes), and again here.
        #expect(checksum == 0xA967_7706_9D62_2325)
        #expect(checksum == referenceFNV([UInt8](repeating: 0, count: 2 * VRAMChecksum.halfwords)))
    }

    @Test func theVRAMChecksumOfAKnownPatternIsItsBytesLittleEndianRowByRow() {
        let known = vram(pattern)
        let bytes = known.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8(truncatingIfNeeded: $0 >> 8)] }
        let checksum = known.withUnsafeBufferPointer(VRAMChecksum.of)
        #expect(checksum == 0x864A_9563_4CED_E325)
        #expect(checksum == referenceFNV(bytes))
        // Read column by column instead, or each halfword big-endian, it is another checksum.
        let byColumns = (0..<1024).flatMap { x in (0..<512).map { y in pattern(x, y) } }
        #expect(byColumns.withUnsafeBufferPointer(VRAMChecksum.of) != checksum)
        #expect(referenceFNV(known.flatMap { [UInt8(truncatingIfNeeded: $0 >> 8), UInt8(truncatingIfNeeded: $0)] }) != checksum)
    }

    @Test func aFullStateCarriesTheSameChecksumAsAnInstructionRecord() {
        let state = FullStateRecord(cycles: 0, pc: 0, gpr: Array(0..<32), hi: 0xAAAA_5555, lo: 0x1234_5678, sr: 0x1000_0000, cause: 0x20, epc: 0xBFC0_0180)
        #expect(state.registerChecksum == 0x96DB_4701_0582_CEA9)
    }
}
#endif
