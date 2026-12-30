import AppKit
@preconcurrency import ScreenCaptureKit

/// macOS does not let an app raise another app's window level, so the window
/// that the user picks is shown live in a floating panel. The system picker
/// grants access to that one window, without the Screen Recording permission.
@MainActor
@Observable
final class PinnedWindowController: NSObject {
    private(set) var isPinned = false
    private(set) var error: String?

    @ObservationIgnored private var stream: SCStream?
    @ObservationIgnored private var panel: NSPanel?

    override init() {
        super.init()
        SCContentSharingPicker.shared.add(self)
    }

    func toggle() {
        error = nil
        if isPinned { unpin() } else { pick() }
    }

    private func pick() {
        let picker = SCContentSharingPicker.shared
        var configuration = SCContentSharingPickerConfiguration()
        configuration.allowedPickerModes = .singleWindow
        configuration.allowsChangingSelectedContent = false
        picker.defaultConfiguration = configuration
        picker.isActive = true
        picker.present(using: .window)
    }

    private func pin(_ filter: SCContentFilter) async {
        unpin()
        let size = filter.contentRect.size
        let scale = CGFloat(filter.pointPixelScale)
        let configuration = SCStreamConfiguration()
        configuration.width = Int(size.width * scale)
        configuration.height = Int(size.height * scale)
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        configuration.showsCursor = false

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        self.stream = stream
        isPinned = true
        showPanel(size: size, processID: Self.processID(of: filter))
        do {
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
            try await stream.startCapture()
            if stream !== self.stream { try await stream.stopCapture() }
        } catch {
            stop(stream, because: error)
        }
    }

    private func unpin() {
        let stream = stream
        self.stream = nil
        isPinned = false
        panel?.orderOut(nil)
        panel = nil
        SCContentSharingPicker.shared.isActive = false
        Task { try? await stream?.stopCapture() }
    }

    private func stop(_ stopped: SCStream, because error: any Error) {
        guard stopped === stream else { return }
        unpin()
        if (error as? SCStreamError)?.code != .userStopped { self.error = error.localizedDescription }
    }

    private func showPanel(size: CGSize, processID: pid_t?) {
        let width = min(size.width, 400)
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: width * size.height / size.width),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.contentAspectRatio = size
        panel.contentView = PinnedWindowView(processID: processID)
        panel.delegate = self
        if let visible = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: visible.maxX - panel.frame.width - 16, y: visible.minY + 16))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    private static func processID(of filter: SCContentFilter) -> pid_t? {
        guard #available(macOS 15.2, *) else { return nil }
        return filter.includedWindows.first?.owningApplication?.processID
    }
}

extension PinnedWindowController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) { unpin() }
}

extension PinnedWindowController: SCContentSharingPickerObserver {
    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?
    ) {
        Task { @MainActor in await pin(filter) }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in if !isPinned { unpin() } }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        Task { @MainActor in self.error = error.localizedDescription }
    }
}

extension PinnedWindowController: SCStreamOutput, SCStreamDelegate {
    nonisolated func stream(
        _ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType
    ) {
        // An idle frame has no image; the panel keeps the last one.
        guard let image = sampleBuffer.imageBuffer, let surface = CVPixelBufferGetIOSurface(image) else { return }
        nonisolated(unsafe) let contents = surface.takeUnretainedValue()
        MainActor.assumeIsolated { panel?.contentView?.layer?.contents = contents }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: any Error) {
        Task { @MainActor in stop(stream, because: error) }
    }
}

/// A drag moves the panel; a click shows the real window.
private final class PinnedWindowView: NSView {
    private let processID: pid_t?

    init(processID: pid_t?) {
        self.processID = processID
        super.init(frame: .zero)
        wantsLayer = true
        layer?.contentsGravity = .resizeAspect
        layer?.backgroundColor = .black
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) { window?.performDrag(with: event) }
    override func mouseUp(with event: NSEvent) {
        guard event.clickCount == 1, let processID else { return }
        NSRunningApplication(processIdentifier: processID)?.activate()
    }
}
