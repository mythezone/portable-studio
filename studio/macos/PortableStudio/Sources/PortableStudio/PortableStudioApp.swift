import AppKit
import SwiftUI

@main
struct PortableStudioApp: App {
    @StateObject private var store = StudioStore()

    var body: some Scene {
        WindowGroup {
            StudioRootView(store: store)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                    // Auto-open current repo if launched from PortableConsole root during dev,
                    // otherwise leave clean dropzone (or let user click Open / Sample).
                    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                    if FileManager.default.fileExists(atPath: cwd.appendingPathComponent("schemas/portable.manifest.schema.json").path) {
                        store.loadWorkspace(cwd)
                    }
                }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("打开工作区目录…") {
                    store.openFolderPanel()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("加载内置示例 Pocket Shift") {
                    store.openBuiltInSample()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }
        }
    }
}
