import SwiftUI
import Darwin
import imgshflCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: WorkspaceModel?
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model?.allowQuit() == false ? .terminateCancel : .terminateNow
    }
}

@main
struct MainApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ViewState private var model = WorkspaceModel()
    @ViewState private var menu = CommandState()

    init() {
        // Keep local previews from materializing cloud placeholders.
        _ = setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES,
                           IOPOL_SCOPE_PROCESS, IOPOL_MATERIALIZE_DATALESS_FILES_OFF)
    }

    var body: some Scene {
        Window("imgshfl", id: "main") {
            WorkspaceView(model: model, menu: $menu)
                .onAppear { delegate.model = model }
                #if APP_INTEGRATION_TEST
                .task { await AppCheck.run(model) }
                #endif
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { event in
                    guard let window = event.object as? NSWindow else { return }
                    model.mainWindowActive = window.identifier?.rawValue == "main"
                }
                .environment(\.locale, model.t.locale)
                .environment(\.appText, model.t)
        }
        .defaultSize(width: 752, height: 496)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified)
        .commands { AppCommands(model: model, state: menu) }
        Settings {
            SettingsView(model: model)
                .environment(\.locale, model.t.locale)
                .environment(\.appText, model.t)
        }
    }
}

// SwiftUI's Commands scene needs a value change to revalidate its cached menu items.
struct CommandState: Equatable {
    var main = true
    var blocked = false
    var canOpen = true
    var canClear = false
    var canApply = false
    var canUndo = false
    var converting = false
    var language = InterfaceLanguage.system
    init() {}
    @MainActor init(_ model: WorkspaceModel) {
        main = model.mainWindowActive
        language = model.language
        blocked = !main || model.showWelcome || model.showHelp || model.showUndoQuestion || model.notice != nil
        canOpen = !model.busy && !blocked
        canClear = canOpen && !model.rows.isEmpty
        canApply = model.canApply && !blocked
        converting = model.converting
        canUndo = model.canUndo && !blocked
    }
}

private struct AppCommands: Commands {
    let model: WorkspaceModel
    let state: CommandState
    private var t: AppText { AppText(state.language) }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(t("Über „imgshfl“")) { AboutPanel.show() }
        }
        CommandGroup(replacing: .newItem) {
            Button(t("Bilder auswählen …"), action: model.choose)
                .keyboardShortcut("o")
                .disabled(!state.canOpen)
            Button(t("Auswahl leeren"), action: model.clear)
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!state.canClear)
            Divider()
            Button(state.converting ? t("Bilder konvertieren") : t("Bilder umbenennen"), action: model.apply)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!state.canApply)
        }
        CommandGroup(replacing: .undoRedo) {
            if state.main {
                Button(t("Umbenennen rückgängig"), action: model.requestUndo)
                    .keyboardShortcut("z")
                    .disabled(!state.canUndo)
            } else {
                Button(t("Widerrufen")) { NSApp.keyWindow?.firstResponder?.undoManager?.undo() }
                    .keyboardShortcut("z")
                Button(t("Wiederholen")) { NSApp.keyWindow?.firstResponder?.undoManager?.redo() }
                    .keyboardShortcut("z", modifiers: [.shift, .command])
            }
        }
        CommandGroup(replacing: .help) {
            Button(t("imgshfl-Hilfe")) { model.showHelp = true }
                .keyboardShortcut("?").disabled(state.blocked)
        }
    }
}

@MainActor
enum AboutPanel {
    // Let AppKit display the version, credits and copyright in the standard panel.
    static func show() {
        guard let graphite = Bundle.main.image(forResource: "AboutLogo-Light"),
              let silver = Bundle.main.image(forResource: "AboutLogo-Dark") else {
            NSApp.orderFrontStandardAboutPanel(nil)
            return
        }
        let mark = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { bounds in
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            (dark ? silver : graphite).draw(in: bounds)
            return true
        }
        mark.cacheMode = .never
        mark.accessibilityDescription = "imgshfl"
        NSApp.orderFrontStandardAboutPanel(options: [.applicationIcon: mark])
    }
}

// Use the macOS 14 property wrapper even on SDKs that also declare the SwiftUI State macro.
typealias ViewState<Value> = SwiftUI.State<Value>
