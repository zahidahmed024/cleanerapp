import AppKit
import SwiftUI

@main
struct CleanerMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()
    @State private var explorer = SpaceExplorer()

    var body: some Scene {
        WindowGroup("Cleaner") {
            ContentView()
                .environment(model)
                .environment(explorer)
                .frame(minWidth: 920, minHeight: 600)
        }
        .commands {
            CommandMenu("Scan") {
                Button("Scan Everything") { model.scanAll() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(model.isScanning)
                Button("Stop Scan") { model.cancelAll() }
                    .keyboardShortcut(".", modifiers: .command)
                    .disabled(!model.isScanning)
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when started with `swift run`: an unbundled binary otherwise gets no Dock icon or focus.
        NSApp.setActivationPolicy(.regular)
        // A bundled .app gets its icon from Info.plist. `swift run` has no bundle,
        // so load the icon from the source tree for development runs.
        if Bundle.main.bundleURL.pathExtension != "app" {
            let projectRoot = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent() // Sources/CleanerApp
                .deletingLastPathComponent() // Sources
                .deletingLastPathComponent()
            if let icon = NSImage(contentsOf: projectRoot.appendingPathComponent("Assets/AppIcon.icns")) {
                NSApp.applicationIconImage = icon
            }
        }
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
