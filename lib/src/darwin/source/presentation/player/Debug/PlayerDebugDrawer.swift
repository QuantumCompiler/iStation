// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI

extension View {
    /// The player's debug drawer, personal builds only (ADR 0026), as the design's `Mac-PlayerDebug` draws
    /// it: the player's inspector, beside the screen while `viewModel.isShowingDebugDrawer`, under "Debug"
    /// and the Personal build chip — `values`, then the TTY, what `tty` gives. The app hands in both from
    /// the Tools pane's view-model (its PC, EPC, HI, LO, SR, CAUSE, cycles and speed, and everything the
    /// console printed), since the player can't import the Tools pane. Closing it by hand is ⌥⌘D's.
    public func playerDebugDrawer<Values: View>(
        _ viewModel: PlayerViewModel, tty: @escaping @MainActor () -> String, @ViewBuilder values: () -> Values
    ) -> some View {
        let values = values()
        return inspector(isPresented: Binding(
            get: { viewModel.isShowingDebugDrawer },
            set: { if $0 != viewModel.isShowingDebugDrawer { viewModel.toggleDebugDrawer() } }
        )) {
            PlayerDebugDrawer(tty: tty, values: values)
                .inspectorColumnWidth(Metrics.layout.inspector)
        }
    }
}

/// The drawer's content: its heading and the Personal build chip, the values the app hands in, and the
/// TTY, monospaced on the screen's black, as the design draws them.
private struct PlayerDebugDrawer<Values: View>: View {
    let tty: @MainActor () -> String
    let values: Values

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.space2) {
                HStack {
                    Text(PlayerDebugText.debug)
                        .textStyle(.body, weight: .semibold)
                    Spacer(minLength: Metrics.space2)
                    Chip(PlayerDebugText.personalBuild, tone: .verify)
                }
                values
                    .textStyle(.caption, monospaced: true)
                Text(PlayerDebugText.tty)
                    .textStyle(.caption, weight: .semibold)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.top, Metrics.space1)
                Text(tty())
                    .textStyle(.caption, monospaced: true)
                    .foregroundStyle(Palette.onScreenSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(Metrics.space2)
                    .frame(minHeight: Metrics.layout.drawerTtyMinHeight, alignment: .top)
                    .background(Palette.screen, in: RoundedRectangle(cornerRadius: Metrics.radiusControl))
            }
            .foregroundStyle(Palette.text)
            .padding(Metrics.space3)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.raised)
    }
}

/// The Tools menu's Debug Drawer (⌥⌘D), personal builds only: shows or hides the drawer while the player
/// holds the window and a run plays with no question open, a check beside it while it shows. The app puts
/// it in its personal-only Tools menu.
public struct DebugDrawerMenuItem: View {
    private let viewModel: PlayerViewModel
    private let isActive: @MainActor () -> Bool

    /// The item over `viewModel`, acting while `isActive` says the player holds the window.
    public init(viewModel: PlayerViewModel, isActive: @escaping @MainActor () -> Bool) {
        self.viewModel = viewModel
        self.isActive = isActive
    }

    public var body: some View {
        Toggle(PlayerDebugText.menuItem, isOn: Binding(
            get: { viewModel.isShowingDebugDrawer },
            set: { if $0 != viewModel.isShowingDebugDrawer { viewModel.toggleDebugDrawer() } }
        ))
        .shortcut(.debugDrawer)
        .disabled(!isActive() || !viewModel.canToggleDebugDrawer)
    }
}

/// The player toolbar's Debug drawer, beside Full screen as the design draws it: pressed while the drawer
/// shows, naming ⌥⌘D in its help.
struct PlayerDebugDrawerButton: View {
    let viewModel: PlayerViewModel

    var body: some View {
        Toggle(isOn: Binding(
            get: { viewModel.isShowingDebugDrawer },
            set: { if $0 != viewModel.isShowingDebugDrawer { viewModel.toggleDebugDrawer() } }
        )) {
            Label(PlayerDebugText.button, systemImage: Symbols.tools)
        }
        .toggleStyle(.button)
        .help(Shortcut.debugDrawer.help(PlayerDebugText.button))
        .disabled(!viewModel.canToggleDebugDrawer)
    }
}

/// The drawer's words, as the design's `html/main.html` writes them, and the Layout board's menu item.
enum PlayerDebugText {
    /// The drawer's heading.
    static let debug = "Debug"
    /// The chip beside it.
    static let personalBuild = "Personal build"
    /// The TTY's heading.
    static let tty = "TTY"
    /// The toolbar's button, and its tooltip before its key.
    static let button = "Debug drawer"
    /// The Tools menu's item, as the Layout board's MENUS writes it.
    static let menuItem = "Debug Drawer"
}

#if DEBUG
/// The design's eight values, standing in for the Tools pane's grid, which the app hands in.
private struct PreviewDrawerValues: View {
    private let values = [
        ("pc", "0xBFC00248"), ("epc", "0xBFC00238"), ("hi", "0x00001234"), ("lo", "0x56789ABC"),
        ("sr", "0x00000000"), ("cause", "0x00000024"), ("cycles", "19,753"), ("speed", "136 M instructions/s"),
    ]

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: Metrics.space3, verticalSpacing: Metrics.space1) {
            ForEach(Array(stride(from: 0, to: values.count, by: 2)), id: \.self) { start in
                GridRow {
                    ForEach(values[start..<start + 2], id: \.0) { pair in
                        HStack(alignment: .firstTextBaseline) {
                            Text(pair.0).foregroundStyle(Palette.secondaryText)
                            Spacer(minLength: Metrics.space1)
                            Text(pair.1)
                        }
                    }
                }
            }
        }
    }
}

/// The player in its window's chrome with the drawer, for the previews: no window moves.
private struct PreviewDrawerWindow: View {
    let viewModel: PlayerViewModel
    var tty = "Nothing printed yet."

    var body: some View {
        NavigationStack {
            PlayerView(viewModel: viewModel)
                .playerChrome(viewModel, idleTitle: "iStation")
                .playerDebugDrawer(viewModel, tty: { tty }) { PreviewDrawerValues() }
        }
        .frame(width: Metrics.layout.windowWidth, height: Metrics.layout.windowHeight)
    }
}

#Preview("Debug drawer") {
    PreviewDrawerWindow(viewModel: PreviewPlayer.debugDrawer())
}

#Preview("Debug drawer, printed") {
    PreviewDrawerWindow(viewModel: PreviewPlayer.debugDrawer(), tty: "BIOS OK\nHello from a program built in code.\n")
}

#Preview("Debug drawer, closed") {
    let player = PreviewPlayer.debugDrawer()
    PreviewDrawerWindow(viewModel: player)
        .task { player.toggleDebugDrawer() }
}

#Preview("Debug drawer's menu item") {
    DebugDrawerMenuItem(viewModel: PreviewPlayer.debugDrawer()) { true }
        .padding(Metrics.space4)
}
#endif
#endif
#endif
