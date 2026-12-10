// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2019 Pedro Cortés
// SPDX-FileCopyrightText: 2026 iStation contributors
// Ported from BluestormDNA/ProjectPSX/ProjectPSX/Devices/TIMERS.cs — Copyright (c) 2019 Pedro Cortés

/// What the GPU tells the timers: its dot-clock divider and whether it is in a blank.
public struct VideoSync: Equatable, Sendable {
    public var dotDivider: Int
    public var hblank: Bool
    public var vblank: Bool

    public init(dotDivider: Int, hblank: Bool, vblank: Bool) {
        self.dotDivider = dotDivider
        self.hblank = hblank
        self.vblank = vblank
    }
}

/// The three root counters at 0x1F801100 + 0x10 × n: value, mode and target, each 16 bits in a
/// 32-bit slot (psx-spx, "Timers"). ProjectPSX's registers and mode bits; the counting is psx-spx's.
///
/// The bus brings the counters up to date on every read and write of theirs, from the cycles the slice
/// has run so far, and at the slice's end; between two of those the blanks don't change, as the bus
/// cuts its advance at each blank's edge (`GPU.cyclesToVideoEdge`). So a counter costs a read of it,
/// never an instruction (ADR 0015 §4).
///
/// Where it departs from ProjectPSX (psx-spx decides):
/// - A read sees the counter at its own cycle; ProjectPSX's counters advance once a slice.
/// - A mode or count write holds the counter for 2 cycles: the next system cycle counts nothing. With
///   reset on target, the counter reads the target for a cycle and then 0000h for 2: on the system
///   clock, a period of target + 2.
/// - The target and FFFFh interrupt when the counter reaches them, not while it is past them: a count
///   written above the target runs on to FFFFh, wraps, and then meets the target.
/// - Sync modes 1 and 2 reset the counter at the blank's start, not throughout it; mode 3 frees the
///   counter at its first blank without rewriting the mode, which still reads back as written.
/// - Timer 2 stops in sync modes 0 and 3 only with bit 0 set; ProjectPSX stops it in mode 3 with
///   synchronization off too.
/// - Toggle mode requests the interrupt only as bit 10 goes to 0, every second event; in pulse mode bit
///   10 reads 1 throughout. With the target at FFFFh and both IRQ enables on, reaching it is two
///   events at once, so in repeat toggle mode bit 10 flips twice and ends where it was (psx-spx doesn't
///   say).
/// - The dot clock and timer 2's eighth keep their remainders; ProjectPSX drops them every slice.
/// - Timer 1 counts each horizontal blank's start however long a slice is.
public final class Timers {
    // One unchecked stored property per counter, not an array: the console ticks all three every slice,
    // and an array in a class pays an exclusivity check and a uniqueness check on each (ADR 0015 §4).
    @exclusivity(unchecked) var timer0 = Timer(number: 0)
    @exclusivity(unchecked) var timer1 = Timer(number: 1)
    @exclusivity(unchecked) var timer2 = Timer(number: 2)

    /// The three counters, in order: a copy, for tools and tests.
    public var timers: [Timer] { [timer0, timer1, timer2] }

    public init() {}

    func read(_ offset: UInt32) -> UInt32 {
        switch offset >> 4 {
        case 0: timer0.read(offset & 0xF)
        case 1: timer1.read(offset & 0xF)
        case 2: timer2.read(offset & 0xF)
        default: 0xFFFF_FFFF
        }
    }

    func write(_ offset: UInt32, _ value: UInt32) {
        switch offset >> 4 {
        case 0: timer0.write(offset & 0xF, value)
        case 1: timer1.write(offset & 0xF, value)
        case 2: timer2.write(offset & 0xF, value)
        default: break
        }
    }

    /// Advances the three counters by `cycles` of the system clock, the blanks unchanged throughout;
    /// returns the interrupts they request, as I_STAT's bits.
    func advance(_ cycles: Int) -> UInt32 {
        var requests: UInt32 = 0
        if timer0.advance(cycles) { requests |= Interrupt.timer0.rawValue }
        if timer1.advance(cycles) { requests |= Interrupt.timer1.rawValue }
        if timer2.advance(cycles) { requests |= Interrupt.timer2.rawValue }
        return requests
    }

    /// The blanks as they are now: a blank's start resets or frees a synced counter, and timer 1 on
    /// the horizontal blank counts one. Returns the interrupts requested, as I_STAT's bits.
    func sync(_ video: VideoSync) -> UInt32 {
        var requests: UInt32 = 0
        if timer0.sync(video) { requests |= Interrupt.timer0.rawValue }
        if timer1.sync(video) { requests |= Interrupt.timer1.rawValue }
        return requests
    }

    /// One root counter.
    public struct Timer: Sendable {
        let number: Int
        public private(set) var counter: UInt32 = 0
        public private(set) var target: UInt32 = 0

        var syncEnable: UInt32 = 0
        var syncMode: UInt32 = 0
        var resetOnTarget: UInt32 = 0
        var irqOnTarget: UInt32 = 0
        var irqOnFFFF: UInt32 = 0
        var irqRepeat: UInt32 = 0
        var irqToggle: UInt32 = 0
        var clockSource: UInt32 = 0
        /// Bit 10: 0 while an interrupt is requested (psx-spx); 1 after a mode write.
        var interruptRequest: UInt32 = 1
        var reachedTarget: UInt32 = 0
        var reachedFFFF: UInt32 = 0

        /// The blank this counter syncs to: timer 0's horizontal, timer 1's vertical.
        var inBlank = false
        /// The horizontal blank, which timer 1 can count.
        var inHorizontalBlank = false
        var dotDivider = 10
        /// Sync mode 3 has seen its blank: the counter runs free.
        var released = false
        var alreadyFired = false
        /// System cycles the counter still holds its value after a write.
        var holdCycles = 0
        /// Reset on target has reached the target: the next tick takes the counter to 0000h.
        var resetPending = false
        /// Toward the next tick: the dot clock's time in `GPU`'s units, or timer 2's cycles toward an
        /// eighth.
        var remainder = 0

        init(number: Int) {
            self.number = number
        }

        mutating func write(_ register: UInt32, _ value: UInt32) {
            switch register {
            case 0x0:
                // psx-spx: the written value holds for 2 cycles before it counts or meets the target.
                counter = value & 0xFFFF
                holdCycles = 1
                resetPending = false
            case 0x4: setMode(value)
            // psx-spx: the target is 16 bits; ProjectPSX keeps all 32.
            case 0x8: target = value & 0xFFFF
            default: break
            }
        }

        /// Reading the mode clears its two "reached" flags.
        mutating func read(_ register: UInt32) -> UInt32 {
            switch register {
            case 0x0: return counter
            case 0x4: return readMode()
            case 0x8: return target
            default: return 0
            }
        }

        /// Whether the counter's clock reaches it now (psx-spx's sync modes).
        var isCounting: Bool {
            guard syncEnable == 1 else { return true }
            if number == 2 { return syncMode == 1 || syncMode == 2 } // 0 and 3 stop it for good
            switch syncMode {
            case 0: return !inBlank // paused in the blank
            case 1: return true // reset at the blank's start
            case 2: return inBlank // reset at the blank's start, paused outside it
            default: return released // paused until the first blank
            }
        }

        /// Counts the system clock itself: no dot clock, blank or divider between.
        var countsSystemCycles: Bool { number == 2 ? clockSource & 0x2 == 0 : clockSource & 0x1 == 0 }

        /// Advances by `elapsed` cycles of the system clock; true when it requests its interrupt.
        mutating func advance(_ elapsed: Int) -> Bool {
            var cycles = elapsed
            if holdCycles > 0 {
                let held = min(holdCycles, cycles)
                holdCycles -= held
                cycles -= held
            }
            guard cycles > 0, isCounting else { return false }
            if countsSystemCycles { return count(cycles) }
            switch number {
            case 0:
                // The dot clock: the video clock (psx-spx's NTSC 53.693175 MHz) over the display
                // mode's divider, its phase the counter's own from its mode write. ProjectPSX's video
                // clock is 11/7 of the CPU's.
                remainder &+= cycles &* GPU.cpuCycleLength
                let dotLength = dotDivider &* GPU.videoCycleLength
                let dots = remainder / dotLength
                remainder &-= dots &* dotLength
                return count(dots)
            case 1:
                return false // the horizontal blank, counted by `sync`
            default:
                remainder &+= cycles // the system clock / 8
                let ticks = remainder >> 3
                remainder &= 7
                return count(ticks)
            }
        }

        /// The blanks as they are now; true when timer 1, counting horizontal blanks, requests its
        /// interrupt.
        mutating func sync(_ video: VideoSync) -> Bool {
            dotDivider = video.dotDivider
            let blank = number == 0 ? video.hblank : video.vblank
            if blank && !inBlank && syncEnable == 1 {
                switch syncMode {
                case 1, 2:
                    counter = 0
                    resetPending = false
                case 3: released = true
                default: break
                }
            }
            inBlank = blank
            guard number == 1 else { return false }
            let starts = video.hblank && !inHorizontalBlank
            inHorizontalBlank = video.hblank
            guard starts, clockSource & 0x1 != 0, holdCycles == 0, isCounting else { return false }
            return count(1)
        }

        /// Counts `ticks` of the counter's clock, meeting the target and FFFFh on the way; true when
        /// either requests the interrupt.
        mutating func count(_ ticks: Int) -> Bool {
            var left = ticks, requested = false
            while left > 0 {
                if resetPending {
                    // psx-spx: from the target to 0000h, which holds for 2 cycles of the system clock.
                    resetPending = false
                    counter = 0
                    left -= 1
                    if countsSystemCycles {
                        if left > 0 { left -= 1 } else { holdCycles = 1 }
                    }
                    continue
                }
                // Ticks until the counter lands on the target, and on FFFFh: 1 through 10000h each.
                let toTarget = Int((target &- counter &- 1) & 0xFFFF) + 1
                let toFFFF = Int((0xFFFF &- counter &- 1) & 0xFFFF) + 1
                let step = min(left, toTarget, toFFFF)
                counter = (counter &+ UInt32(step)) & 0xFFFF
                left -= step
                if step == toTarget {
                    reachedTarget = 1
                    if irqOnTarget == 1 && fire() { requested = true }
                    if resetOnTarget == 1 { resetPending = true }
                }
                if step == toFFFF {
                    reachedFFFF = 1
                    if irqOnFFFF == 1 && fire() { requested = true }
                }
            }
            return requested
        }

        /// An interrupt event: once or repeatedly, as a pulse or a toggle of bit 10 (psx-spx); true
        /// when the interrupt is requested.
        mutating func fire() -> Bool {
            if irqRepeat == 0 && alreadyFired { return false }
            if irqToggle == 1 {
                interruptRequest ^= 1
                guard interruptRequest == 0 else { return false } // only 1 to 0 interrupts
            }
            alreadyFired = true
            return true
        }

        mutating func setMode(_ value: UInt32) {
            syncEnable = value & 0x1
            syncMode = (value >> 1) & 0x3
            resetOnTarget = (value >> 3) & 0x1
            irqOnTarget = (value >> 4) & 0x1
            irqOnFFFF = (value >> 5) & 0x1
            irqRepeat = (value >> 6) & 0x1
            irqToggle = (value >> 7) & 0x1
            clockSource = (value >> 8) & 0x3
            interruptRequest = 1
            alreadyFired = false
            counter = 0
            // psx-spx: 0000h holds for 2 cycles after a mode write.
            holdCycles = 1
            resetPending = false
            released = false
            remainder = 0
        }

        mutating func readMode() -> UInt32 {
            let mode = syncEnable | syncMode << 1 | resetOnTarget << 3 | irqOnTarget << 4 | irqOnFFFF << 5
                | irqRepeat << 6 | irqToggle << 7 | clockSource << 8 | interruptRequest << 10
                | reachedTarget << 11 | reachedFFFF << 12
            reachedTarget = 0
            reachedFFFF = 0
            return mode
        }
    }
}
