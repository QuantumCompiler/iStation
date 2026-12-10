// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if DEBUG
import BusinessPS1

/// Pictures for `FrameView`'s previews, built in code: test patterns at 320 × 240, never a frame of a
/// game or a BIOS, each cut at a frame of its own, as a picture is known by its frame.
enum PreviewPictures {
    /// The pictures' size: the commonest PS1 mode, 320 × 240.
    static let width = 320, height = 240

    /// At 15 bits: eight colour bars over two thirds of the picture, then the 32 levels of grey 15 bits
    /// hold, left to right, one pixel set with the mask bit, which display ignores.
    static let fifteenBit: FramePicture? = {
        let bars: [(red: UInt16, green: UInt16, blue: UInt16)] = [
            (31, 31, 31), (31, 31, 0), (0, 31, 31), (0, 31, 0), (31, 0, 31), (31, 0, 0), (0, 0, 31), (0, 0, 0),
        ]
        var bytes: [UInt8] = []
        bytes.reserveCapacity(width * height * 2)
        for y in 0..<height {
            for x in 0..<width {
                var halfword: UInt16
                if y < height * 2 / 3 {
                    let bar = bars[x * bars.count / width]
                    halfword = bar.red | bar.green << 5 | bar.blue << 10
                } else {
                    let level = UInt16(x * 32 / width)
                    halfword = level | level << 5 | level << 10
                }
                if x == width / 2, y == height / 2 { halfword |= 0x8000 }
                bytes.append(UInt8(halfword & 0xFF))
                bytes.append(UInt8(halfword >> 8))
            }
        }
        return PS1Picture(width: width, height: height, depth: .fifteenBit, bytes: bytes, frame: 1).map(FramePicture.init)
    }()

    /// At 24 bits: red rising from left to right and green from top to bottom over half-strength blue,
    /// shades 15 bits would draw in bands.
    static let twentyFourBit: FramePicture? = {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(width * height * 3)
        for y in 0..<height {
            for x in 0..<width {
                bytes.append(UInt8(x * 255 / (width - 1)))
                bytes.append(UInt8(y * 255 / (height - 1)))
                bytes.append(128)
            }
        }
        return PS1Picture(width: width, height: height, depth: .twentyFourBit, bytes: bytes, frame: 2).map(FramePicture.init)
    }()
}
#endif
