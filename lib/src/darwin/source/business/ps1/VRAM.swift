// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2019 Pedro Cortés
// SPDX-FileCopyrightText: 2026 iStation contributors
// Ported from BluestormDNA/ProjectPSX/ProjectPSX/Devices/GPU/VRAM.cs — Copyright (c) 2019 Pedro Cortés

/// The GPU's 1 MB of VRAM: 1024 × 512 halfwords, row by row, each a 15-bit colour (red in bits 0–4,
/// green 5–9, blue 10–14) and its mask bit, 15 (psx-spx, "GPU Video Memory (VRAM)"). Allocated once,
/// with the GPU, and never again.
///
/// ProjectPSX keeps two: a 32-bit copy, 8 bits a channel, that everything draws into, and a 16-bit
/// one only uploads reach, which its 4- and 8-bit textures read. Here there is one, as psx-spx describes
/// it (the decision of 2026-11-29): every command reads and writes the same halfwords, so a texture page
/// the GPU drew or filled reads as drawn, and GPUREAD reads back exactly what was written.
final class VRAM {
    // Literals, so the hot path reads no global.
    static var width: Int { 1024 }
    static var height: Int { 512 }
    static var count: Int { 1024 * 512 }

    /// The halfwords, `y * 1024 + x`. Every write goes through the subscript, which keeps it inside.
    let pixels: UnsafeMutablePointer<UInt16>

    init() {
        pixels = .allocate(capacity: Self.count)
        pixels.initialize(repeating: 0, count: Self.count)
    }

    deinit { pixels.deallocate() }

    /// The halfword at (`x`, `y`), each wrapped to VRAM's edges (`& 0x3FF`, `& 0x1FF`) as psx-spx's
    /// transfers wrap: no coordinate a guest sends reaches outside it.
    @inline(__always)
    subscript(x: Int, y: Int) -> UInt16 {
        get { pixels[((y & 0x1FF) << 10) | (x & 0x3FF)] }
        set { pixels[((y & 0x1FF) << 10) | (x & 0x3FF)] = newValue }
    }

    /// Row `y`'s first halfword, `y` wrapped to VRAM's height.
    @inline(__always)
    func row(_ y: Int) -> UnsafeMutablePointer<UInt16> { pixels + ((y & 0x1FF) << 10) }
}

extension GPU {
    /// VRAM's 1024 × 512 halfwords, row by row (`y * 1024 + x`), read-only, for a test, a tool or a
    /// snapshot between frames; as `PS1Bus.withRAM(_:)` hands out RAM. The buffer is valid only inside
    /// `body`.
    public func withVRAM<Result>(_ body: (UnsafeBufferPointer<UInt16>) throws -> Result) rethrows -> Result {
        try body(UnsafeBufferPointer(start: vram.pixels, count: VRAM.count))
    }
}
