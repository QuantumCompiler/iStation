// swift-tools-version: 6.0
// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors
import PackageDescription

// A personal tool, outside the iStation package: runs the Swift PS1 console with TraceKit recording,
// writes the CPU-check program, the GPU bench and the GPU checks, and diffs traces and VRAM dumps
// (v0.0.1 items 3d and 3g, v0.1.0 items 8a and 8b). Nothing here ships.
//
// TraceKit compiles only where it is wanted (ADR 0026): its every file sits inside
// `#if PERSONAL_BUILD || TRACEKIT`, so a debug build has it through the package's PERSONAL_BUILD and a
// release build only with `-Xswiftc -DTRACEKIT` — `swift build -c release -Xswiftc -DTRACEKIT`. The
// same PERSONAL_BUILD here lets main.swift refuse, at compile time, a build that has neither.
let package = Package(
    name: "istation-run",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../..")],
    targets: [
        .executableTarget(
            name: "istation-run",
            dependencies: [.product(name: "PS1Core", package: "darwin"), .product(name: "TraceKit", package: "darwin")],
            path: "Sources",
            swiftSettings: [.define("PERSONAL_BUILD", .when(configuration: .debug))]
        ),
    ]
)
