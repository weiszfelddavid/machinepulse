import AppKit

/// A colored border around every display, above all windows. Clicks go through it.
@MainActor
final class ScreenBorder {
    private var windows: [NSWindow] = []

    var isVisible: Bool { windows.contains(where: \.isVisible) }

    func show(_ color: NSColor?) {
        guard let color else { return windows.forEach { $0.orderOut(nil) } }
        if windows.map(\.frame) != NSScreen.screens.map(\.frame) {
            windows.forEach { $0.orderOut(nil) }
            windows = NSScreen.screens.map { Self.window(frame: $0.frame) }
        }
        for window in windows {
            window.contentView?.layer?.borderColor = color.cgColor
            window.orderFrontRegardless()
        }
    }

    private static func window(frame: CGRect) -> NSWindow {
        let window = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.animationBehavior = .none
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.contentView?.wantsLayer = true
        window.contentView?.layer?.borderWidth = 5
        return window
    }
}
