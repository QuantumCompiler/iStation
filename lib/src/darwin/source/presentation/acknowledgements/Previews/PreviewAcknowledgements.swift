// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if DEBUG
import Foundation

/// Acknowledgements view-models for previews, over entries shaped like the acknowledgements list's,
/// held in memory and reached through the view-model's initializer (ADR 0021 §3): a preview never reads
/// the bundled list.
@MainActor
enum PreviewAcknowledgements {
    /// No notices.
    static func empty() -> AcknowledgementsViewModel {
        AcknowledgementsViewModel()
    }

    /// The two notices both apps carry.
    static func listed() -> AcknowledgementsViewModel {
        AcknowledgementsViewModel(entries: Array(entries.prefix(2)))
    }

    /// The six notices the Mac app carries, as the `Mac-Acknowledgements` board lists them.
    static func mac() -> AcknowledgementsViewModel {
        AcknowledgementsViewModel(entries: entries)
    }

    /// The two notices both apps carry, ProjectPSX's opened in full through its intent.
    static func noticeShown() -> AcknowledgementsViewModel {
        let screen = listed()
        screen.showNotice(of: screen.entries[1])
        return screen
    }

    /// Entries shaped like the list's, their notices cut to the copyright line, except ProjectPSX's, kept
    /// whole as the list writes it, for the notice shown in full.
    private static let entries: [Acknowledgement] = [
        entry("iStation", "MIT", "MIT License\n\nCopyright (c) 2026 iStation contributors", "https://github.com/QuantumCompiler/iStation"),
        entry("ProjectPSX", "MIT", mitNotice, "https://github.com/BluestormDNA/ProjectPSX"),
        entry("Play!", "BSD-2-Clause", "Copyright (c) 2006-2026, Jean-Philip Desjardins\nAll rights reserved.", "https://github.com/jpd002/Play-"),
        entry("Play! Framework", "BSD-2-Clause", "Copyright (c) 2006-2026, Jean-Philip Desjardins\nAll rights reserved.", "https://github.com/jpd002/Play--Framework"),
        entry("Play! CodeGen", "BSD-2-Clause", "Copyright (c) 2010-2026, Jean-Philip Desjardins\nAll rights reserved.", "https://github.com/jpd002/Play--CodeGen"),
        entry("Nuanceur", "BSD-2-Clause", "Copyright (c) 2016-2026, Jean-Philip Desjardins\nAll rights reserved.", "https://github.com/jpd002/Nuanceur"),
    ]

    /// ProjectPSX's notice as the acknowledgements list writes it.
    private static let mitNotice = """
        MIT License

        Copyright (c) 2019 Pedro Cortés

        Permission is hereby granted, free of charge, to any person obtaining a copy
        of this software and associated documentation files (the "Software"), to deal
        in the Software without restriction, including without limitation the rights
        to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
        copies of the Software, and to permit persons to whom the Software is
        furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all
        copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
        IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
        FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
        LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
        OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
        SOFTWARE.
        """

    private static func entry(_ name: String, _ licence: String, _ notice: String, _ source: String) -> Acknowledgement {
        Acknowledgement(name: name, licence: licence, notice: notice, source: URL(string: source)!)
    }
}
#endif
