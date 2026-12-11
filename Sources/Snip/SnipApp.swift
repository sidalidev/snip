import AppKit
import SwiftUI

@main
enum Entry {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if CLI.handles(args) {
            exit(CLI.run(args))
        }
        SnipApp.main()
    }
}

struct SnipApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("Snip", id: "main") {
            ContentView()
                .frame(minWidth: 720, minHeight: 500)
        }
        .defaultSize(width: 980, height: 680)
        .commands { SnipCommands() }

        Window("About Snip", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in Updater.shared.start() }
        // Single-key shortcuts go to the video first, before a focused button can take them.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { AppDelegate.handleVideoKey(event) } ? nil : event
        }
    }

    @MainActor
    private static func handleVideoKey(_ event: NSEvent) -> Bool {
        let model = AppModel.shared
        guard model.hasVideo, NSApp.modalWindow == nil,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
              let window = event.window, !(window is NSPanel), window.attachedSheet == nil,
              window.title != "About Snip",
              !(window.firstResponder is NSText) else { return false }
        switch event.keyCode {
        case 49: model.togglePlay(); return true
        case 123: model.step(-1); return true
        case 124: model.step(1); return true
        default: break
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "i": model.setIn(); return true
        case "o": model.setOut(); return true
        case "c": model.toggleCrop(); return true
        default: return false
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: { $0.isFileURL }) else { return }
        Task { @MainActor in AppModel.shared.open(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    @MainActor
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard AppModel.shared.isExporting else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "An export is running"
        alert.informativeText = "Quitting stops it and removes the unfinished file."
        alert.addButton(withTitle: "Keep exporting")
        alert.addButton(withTitle: "Stop and quit")
        if alert.runModal() == .alertSecondButtonReturn {
            AppModel.shared.cancelExport()
            return .terminateNow
        }
        return .terminateCancel
    }
}

struct SnipCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    private var model: AppModel { AppModel.shared }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Snip") { openWindow(id: "about") }
            Button("Check for Updates…") { Updater.shared.check(manual: true) }
        }
        CommandGroup(replacing: .newItem) {
            Button("Open…") { model.showOpenPanel() }
                .keyboardShortcut("o")
        }
        CommandGroup(replacing: .saveItem) {
            Button("Export") { model.export() }
                .keyboardShortcut("e")
        }
        CommandMenu("Video") {
            Button("Play or pause") { model.togglePlay() }
                .keyboardShortcut(.space, modifiers: [])
            Divider()
            Button("Set start at playhead") { model.setIn() }
                .keyboardShortcut("i", modifiers: [])
            Button("Set end at playhead") { model.setOut() }
                .keyboardShortcut("o", modifiers: [])
            Button("Use whole video") { model.clearTrim() }
            Button("Trim…") { model.beginTrim() }
                .keyboardShortcut("t")
            Divider()
            Button("Previous frame") { model.step(-1) }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button("Next frame") { model.step(1) }
                .keyboardShortcut(.rightArrow, modifiers: [])
            Divider()
            Button("Crop") { model.toggleCrop() }
                .keyboardShortcut("c", modifiers: [])
        }
    }
}
