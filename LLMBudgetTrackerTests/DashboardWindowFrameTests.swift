import AppKit
import XCTest

final class DashboardWindowFrameTests: XCTestCase {
    @MainActor
    func testFreshWindowUsesDefaultContentSizeAndMinimum() {
        withAutosaveName { name in
            let window = makeWindow(name: name)
            defer { releaseWindow(window) }
            assertDefaultFrame(window)
        }
    }

    @MainActor
    func testMoveAndResizeRestoreInFreshWindow() throws {
        try assertRestoration(move: true, resize: true)
    }

    @MainActor
    func testMoveOnlyRestoresInFreshWindow() throws {
        try assertRestoration(move: true, resize: false)
    }

    @MainActor
    func testResizeOnlyRestoresInFreshWindow() throws {
        try assertRestoration(move: false, resize: true)
    }

    @MainActor
    func testReopenKeepsCurrentFrame() throws {
        try withAutosaveName { name in
            let window = makeWindow(name: name)
            defer { releaseWindow(window) }
            window.orderFront(nil)
            try changeFrame(window, move: true, resize: true)
            let expected = window.frame
            window.close()
            window.makeKeyAndOrderFront(nil)
            XCTAssertEqual(window.frame, expected)
            XCTAssertEqual(window.contentMinSize, NSSize(width: 560, height: 420))
        }
    }

    @MainActor
    func testResetWhileOpenClearsFrameAndDisablesLaterSaves() throws {
        try assertReset(closeBeforeReset: false)
    }

    @MainActor
    func testResetAfterCloseClearsFrameAndDisablesLaterSaves() throws {
        try assertReset(closeBeforeReset: true)
    }

    func testFrameKeyIsInventoried() {
        XCTAssertEqual(StorageKeys.Dashboard.frameKey, "NSWindow Frame " + StorageKeys.Dashboard.autosaveName)
        XCTAssertTrue(StorageKeys.allKeys.contains(StorageKeys.Dashboard.frameKey))
    }

    @MainActor
    private func assertRestoration(move: Bool, resize: Bool) throws {
        try withAutosaveName { name in
            let original = makeWindow(name: name)
            defer { releaseWindow(original) }
            original.orderFront(nil)
            try changeFrame(original, move: move, resize: resize)
            let expected = original.frame
            waitForAutosave(name)
            XCTAssertNotNil(UserDefaults.standard.string(forKey: frameKey(name)))
            if !move || !resize { original.close() }
            original.setFrameAutosaveName("")
            let restored = makeWindow(name: name)
            defer { releaseWindow(restored) }
            assertFrame(restored.frame, equals: expected)
            XCTAssertEqual(restored.contentMinSize, NSSize(width: 560, height: 420))
        }
    }

    @MainActor
    private func assertReset(closeBeforeReset: Bool) throws {
        try withAutosaveName { name in
            let domain = "DashboardWindowFrameTests.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
            defer { defaults.removePersistentDomain(forName: domain) }
            defaults.set(true, forKey: "resetSentinel")
            let original = makeWindow(name: name)
            defer { releaseWindow(original) }
            original.orderFront(nil)
            try changeFrame(original, move: true, resize: true)
            waitForAutosave(name)
            let saved = try XCTUnwrap(UserDefaults.standard.string(forKey: frameKey(name)))
            defaults.set(saved, forKey: frameKey(name))
            if closeBeforeReset { original.close() }

            DashboardWindowFrame.resetDefaults(in: defaults, domainName: domain, autosaveName: name)

            XCTAssertNil(defaults.object(forKey: "resetSentinel"))
            XCTAssertNil(defaults.object(forKey: frameKey(name)))
            XCTAssertNil(UserDefaults.standard.object(forKey: frameKey(name)))
            XCTAssertEqual(original.frameAutosaveName, "")
            original.setFrameOrigin(NSPoint(x: original.frame.minX + 5, y: original.frame.minY + 5))
            original.close()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
            XCTAssertNil(UserDefaults.standard.object(forKey: frameKey(name)))
            let fresh = makeWindow(name: name)
            defer { releaseWindow(fresh) }
            assertDefaultFrame(fresh)
        }
    }

    @MainActor
    private func makeWindow(name: String) -> NSWindow {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        DashboardWindowFrame.configure(window, autosaveName: name)
        return window
    }

    @MainActor
    private func releaseWindow(_ window: NSWindow) {
        window.setFrameAutosaveName("")
        window.close()
    }

    @MainActor
    private func changeFrame(_ window: NSWindow, move: Bool, resize: Bool) throws {
        let screen = try XCTUnwrap(window.screen ?? NSScreen.main)
        let visible = screen.visibleFrame
        guard visible.width >= 800, visible.height >= 650 else {
            throw XCTSkip("Requires an 800×650 visible screen for an on-screen nondefault frame")
        }
        if resize { window.setContentSize(NSSize(width: 760, height: 580)) }
        if move { window.setFrameOrigin(NSPoint(x: visible.minX + 12, y: visible.minY + 12)) }
    }

    @MainActor
    private func assertDefaultFrame(_ window: NSWindow) {
        XCTAssertEqual(window.contentRect(forFrameRect: window.frame).size, NSSize(width: 720, height: 560))
        XCTAssertEqual(window.contentMinSize, NSSize(width: 560, height: 420))
        let before = window.frame
        window.center()
        assertFrame(window.frame, equals: before)
    }

    @MainActor
    private func assertFrame(_ frame: NSRect, equals expected: NSRect) {
        XCTAssertEqual(frame.origin.x, expected.origin.x, accuracy: 1)
        XCTAssertEqual(frame.origin.y, expected.origin.y, accuracy: 1)
        XCTAssertEqual(frame.width, expected.width, accuracy: 1)
        XCTAssertEqual(frame.height, expected.height, accuracy: 1)
    }

    @MainActor
    private func waitForAutosave(_ name: String) {
        let deadline = Date(timeIntervalSinceNow: 1)
        while UserDefaults.standard.object(forKey: frameKey(name)) == nil && Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        }
    }

    private func frameKey(_ name: String) -> String { "NSWindow Frame " + name }

    @MainActor
    private func withAutosaveName(_ body: (String) throws -> Void) rethrows {
        let name = "DashboardWindowFrameTests.\(UUID().uuidString)"
        defer { NSWindow.removeFrame(usingName: name) }
        try body(name)
    }
}
