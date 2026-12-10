// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
/// One of the Console tab's values, as the design writes it: its name ("pc", "r4 a0") and its value
/// ("0xBFC00248", "19,753"), with its unit apart when it has one (the speed's "136 M" and
/// "instructions/s"), a register holding zero drawn muted. Personal builds only (ADR 0026).
public struct ConsoleValue: Sendable, Equatable, Identifiable {
    /// The value's name.
    public let name: String
    /// The value, written as the design writes it, without its unit.
    public let value: String
    /// The value's unit, written after it — the speed's "instructions/s" — or nil. Kept apart so a cell
    /// too narrow for both on one line breaks between them, never inside either.
    public let unit: String?
    /// Whether it is a register holding zero, which the design draws muted.
    public let isZero: Bool
    /// Its name, which is unique among the tab's values.
    public var id: String { name }

    /// A value named `name`, written `value`, in `unit` when it has one.
    public init(_ name: String, _ value: String, unit: String? = nil, isZero: Bool = false) {
        self.name = name
        self.value = value
        self.unit = unit
        self.isZero = isZero
    }

    /// The value and its unit as one line writes them: "136 M instructions/s".
    public var text: String {
        unit.map { "\(value) \($0)" } ?? value
    }
}
#endif
