import AppKit

@MainActor
enum DashboardWindowFrame {
    private static let windows = NSHashTable<NSWindow>.weakObjects()

    static func configure(_ window: NSWindow, autosaveName: String = StorageKeys.Dashboard.autosaveName) {
        window.setContentSize(NSSize(width: 720, height: 560))
        window.contentMinSize = NSSize(width: 560, height: 420)
        if !window.setFrameUsingName(autosaveName) {
            window.center()
        }
        window.setFrameAutosaveName(autosaveName)
        windows.add(window)
    }

    static func resetDefaults(
        in defaults: UserDefaults = .standard,
        domainName: String,
        autosaveName: String = StorageKeys.Dashboard.autosaveName
    ) {
        for window in windows.allObjects where window.frameAutosaveName == autosaveName {
            window.setFrameAutosaveName("")
        }
        NSWindow.removeFrame(usingName: autosaveName)
        defaults.removePersistentDomain(forName: domainName)
    }
}
