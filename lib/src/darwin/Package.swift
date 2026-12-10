// swift-tools-version: 6.0
import PackageDescription

// MARK: - The module map (ADR 0002)
//
// The layer law's one declaration. Each `Module` row is one module: its layer, its name, and the
// modules it may import, by target name. A row becomes a library target `<Layer><Name>` built from
// source/<layer>/<name in lowercase>/, and a test target `<Layer><Name>Tests` built from
// tests/<layer>/<name in lowercase>/ that may also use the shared fixtures listed in `testSupport:`.
// `derivedFrom:` names the permissive reference a module is ported from (ADRs 0013, 0014): every file in
// it then carries that reference's notice and a provenance line; omitted, the module is iStation's own.
// A module with `derivedFrom:` is a core, and compiles at `-O` in the debug configuration too
// (`coreOptimization`, ADR 0027).
//
// ArchitectureTests (tests/architecture/) parses these rows: keep each row on one line, in this form.
// A new module is a new row here, its two directories, its name on its layer's CLAUDE.md card and a
// row in lib/documentation/adrs/darwin/module-map.md, all in the same change.

enum Layer: String, CaseIterable { case infrastructure, data, business, presentation }

/// Where a module's code comes from: iStation's own, ProjectPSX (MIT, PS1) or Play! (BSD-2-Clause, PS2).
enum Derivation: String { case none, projectPSX, play }

let modules: [Module] = [
    Module(.infrastructure, "Bytes"),

    Module(.data, "ISO9660", uses: ["InfrastructureBytes"], testSupport: ["SupportSandbox", "SupportDiscFixtures"]),
    Module(.data, "SystemCNF"),
    Module(.data, "Playlists", testSupport: ["SupportSandbox"]),
    Module(.data, "Library", uses: ["DataPlaylists"], testSupport: ["SupportSandbox"]),
    Module(.data, "Tracing", testSupport: ["SupportSandbox"]),

    Module(.business, "R3000A", testSupport: ["SupportMIPS", "SupportR3000ATrace", "SupportSandbox"], derivedFrom: .projectPSX),
    Module(.business, "PS1", uses: ["BusinessR3000A"], testSupport: ["SupportMIPS", "SupportR3000ATrace", "SupportSandbox"], derivedFrom: .projectPSX),
    Module(.business, "Session", uses: ["BusinessPS1", "BusinessR3000A"], testSupport: ["SupportMIPS"]),

    Module(.presentation, "Styles"),
    Module(.presentation, "Player", uses: ["BusinessPS1", "BusinessSession", "PresentationStyles"], testSupport: ["SupportSandbox"]),
    Module(.presentation, "BIOS", uses: ["BusinessPS1", "BusinessSession", "DataLibrary", "PresentationStyles"], testSupport: ["SupportSandbox"]),
    Module(.presentation, "Library", uses: ["BusinessPS1", "BusinessSession", "DataLibrary", "PresentationStyles"], testSupport: ["SupportSandbox"]),
    Module(.presentation, "Acknowledgements", uses: ["PresentationStyles"]),
    Module(.presentation, "Settings", uses: ["PresentationStyles"], testSupport: ["SupportSandbox"]),
    Module(.presentation, "Shortcuts", uses: ["PresentationStyles"]),
    Module(.presentation, "Tools", uses: ["BusinessPS1", "BusinessR3000A", "BusinessSession", "DataTracing", "PresentationStyles"], testSupport: ["SupportMIPS", "SupportSandbox"]),
]

/// Shared test fixtures and fakes, each at the lowest layer whose tests use it (ADR 0025).
/// A row becomes a library target `Support<Name>` built from tests/support/<name in lowercase>/.
let testSupport: [Support] = [
    Support(.infrastructure, "Sandbox"),
    Support(.data, "DiscFixtures"),
    Support(.business, "MIPS"),
    Support(.business, "R3000ATrace", uses: ["BusinessR3000A", "DataTracing"]),
]

/// The library products the apps in iStation.xcodeproj link (ADR 0026). The apps are the entry
/// points: nothing in the package is an executable, and nothing imports an app.
let products: [Product] = [
    .library(name: "PS1Core", targets: ["BusinessR3000A", "BusinessPS1", "BusinessSession"]),
    .library(name: "EmuKit", targets: ["DataLibrary", "PresentationStyles", "PresentationPlayer", "PresentationBIOS", "PresentationLibrary", "PresentationAcknowledgements", "PresentationSettings", "PresentationShortcuts", "PresentationTools"]),
    // Personal builds only: no app links it itself. EmuKit depends on it through PresentationTools, every file
    // of which sits under #if PERSONAL_BUILD, and Xcode links a product into every configuration of an app, so
    // its every file sits wholly inside #if PERSONAL_BUILD || TRACEKIT (ADR 0026, item 5f; ArchitectureTests'
    // traceKitCompilesOnlyWhereItIsWanted): the App Store routine compiles it empty, and its Release binaries,
    // macOS and iOS, hold no DataTracing or PresentationTools symbol (nm -m, measured 2026-11-28; 480 of
    // TraceKit's before). A tool's release build — istation-run's — has it only with -Xswiftc -DTRACEKIT.
    .library(name: "TraceKit", targets: ["DataTracing"]),
]

/// `PERSONAL_BUILD` guards every tool and debug view (ADR 0026). The personal routine builds the
/// package in its debug configuration, the App Store routine in release, so release code never sees it.
/// TraceKit's files also compile under `TRACEKIT`, which only a tool's or a test run's `-Xswiftc -DTRACEKIT` defines.
let settings: [SwiftSetting] = [.define("PERSONAL_BUILD", .when(configuration: .debug))]

/// The cores — every module the map marks `derivedFrom:` a reference — compile at `-O` in the debug
/// configuration too, so the personal build runs a console at full speed (ADR 0027, item M4): at `-Onone`
/// a frame looping in RAM took 41.5 ms of the 16.7 it is given, and the personal app ran 18 frames a
/// second; with the cores optimized, 6.3 ms and 60. Everything else stays at `-Onone`, fully debuggable;
/// in LLDB a core's breakpoints still stop, but its locals read "optimized out". To step through a core
/// with every local, empty this list for that session and never commit it (DEVELOPER.md → The two
/// routines). Release builds are optimized whatever it says.
let coreOptimization: [SwiftSetting] = [.unsafeFlags(["-O"], .when(configuration: .debug))]

/// The fixtures in a module's test directory, by test target: a persisted format's recorded shapes —
/// each released one, never edited (ADR 0026 §5) — and the made-up records its defaults are tested
/// with. Its tests read them from the repository by `#filePath`, so SwiftPM leaves them out of the
/// target instead of warning that they are unhandled.
let testFixtures: [String: [String]] = ["DataLibraryTests": ["Fixtures"]]

// MARK: - Targets, generated from the map

struct Module {
    let layer: Layer
    let name: String
    let uses: [String]
    let testSupport: [String]
    let derivedFrom: Derivation

    init(_ layer: Layer, _ name: String, uses: [String] = [], testSupport: [String] = [], derivedFrom: Derivation = .none) {
        self.layer = layer
        self.name = name
        self.uses = uses
        self.testSupport = testSupport
        self.derivedFrom = derivedFrom
    }

    var target: String { layer.rawValue.prefix(1).uppercased() + layer.rawValue.dropFirst() + name }
    var path: String { "source/\(layer.rawValue)/\(name.lowercased())" }
    var testPath: String { "tests/\(layer.rawValue)/\(name.lowercased())" }
    /// The module's Swift settings: `settings`, and for a core `coreOptimization` too (ADR 0027).
    var swiftSettings: [SwiftSetting] { derivedFrom == .none ? settings : settings + coreOptimization }
}

struct Support {
    let layer: Layer
    let name: String
    let uses: [String]

    init(_ layer: Layer, _ name: String, uses: [String] = []) {
        self.layer = layer
        self.name = name
        self.uses = uses
    }

    var target: String { "Support" + name }
    var path: String { "tests/support/\(name.lowercased())" }
}

func dependencies(_ names: [String]) -> [Target.Dependency] {
    names.map { .target(name: $0) }
}

let package = Package(
    name: "iStation",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: products,
    targets: modules.flatMap { module -> [Target] in
        [
            .target(name: module.target, dependencies: dependencies(module.uses), path: module.path, swiftSettings: module.swiftSettings),
            .testTarget(
                name: module.target + "Tests",
                dependencies: dependencies([module.target] + module.testSupport),
                path: module.testPath,
                exclude: testFixtures[module.target + "Tests"] ?? [],
                swiftSettings: settings
            ),
        ]
    } + testSupport.map { support in
        .target(name: support.target, dependencies: dependencies(support.uses), path: support.path, swiftSettings: settings)
    } + [
        // The layering, layer-context and project-rule checks (ADRs 0002, 0013, 0014, 0017, 0021–0027). Reads files only.
        .testTarget(name: "ArchitectureTests", path: "tests/architecture"),
    ]
)
