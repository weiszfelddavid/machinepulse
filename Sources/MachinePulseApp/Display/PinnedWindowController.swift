import AppKit
@preconcurrency import ScreenCaptureKit

/// macOS does not let an app raise another app's window level, so the window
/// that the user picks is shown live in a floating panel. The system picker
/// grants access to that one window, without the Screen Recording permission.
/// Only the automatic Tapo pin, which has no picker, needs that permission.
@MainActor
@Observable
final class PinnedWindowController: NSObject {
    private(set) var isPinned = false
    private(set) var alertsOnMotion = false
    private(set) var error: String?
    private(set) var pinsTapo = UserDefaults.standard.bool(forKey: pinsTapoKey)

    private static let pinsTapoKey = "pinsTapo"
    private nonisolated static let tapoBundleID = "com.tplink.tapo"

    @ObservationIgnored private var stream: SCStream?
    @ObservationIgnored private var panel: NSPanel?

    override init() {
        super.init()
        SCContentSharingPicker.shared.add(self)
    }

    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == Self.tapoBundleID else { return }
            MainActor.assumeIsolated { self?.pinTapo() }
        }
        pinTapo()
    }

    func setPinsTapo(_ isOn: Bool) {
        pinsTapo = isOn
        UserDefaults.standard.set(isOn, forKey: Self.pinsTapoKey)
        error = nil
        pinTapo()
    }

    /// Pins the Tapo window, with motion alerts on, as soon as Tapo shows one.
    private func pinTapo() {
        guard pinsTapo,
            let tapo = NSRunningApplication.runningApplications(withBundleIdentifier: Self.tapoBundleID).first
        else { return }
        guard CGRequestScreenCaptureAccess() else {
            error = "To pin Tapo, allow Screen Recording for MachinePulse in System Settings, then reopen MachinePulse."
            return
        }
        Task {
            while pinsTapo, !isPinned, !tapo.isTerminated {
                if let window = await Self.mainWindow(of: tapo.processIdentifier), !isPinned {
                    await pin(SCContentFilter(desktopIndependentWindow: window))
                    if isPinned, !alertsOnMotion { toggleMotionAlerts() }
                    return
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private static func mainWindow(of processID: pid_t) async -> SCWindow? {
        let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        return content?.windows
            .filter { $0.owningApplication?.processID == processID && $0.windowLayer == 0 && $0.frame.height > 100 }
            .max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
    }

    func toggle() {
        error = nil
        if isPinned { unpin() } else { pick() }
    }

    func toggleMotionAlerts() {
        alertsOnMotion.toggle()
        pinnedView?.setMotionAlerts(alertsOnMotion)
    }

    private var pinnedView: PinnedWindowView? { panel?.contentView as? PinnedWindowView }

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
        error = nil
        let size = filter.contentRect.size
        let scale = CGFloat(filter.pointPixelScale)
        let configuration = SCStreamConfiguration()
        configuration.width = Int(size.width * scale)
        configuration.height = Int(size.height * scale)
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        configuration.showsCursor = false
        // The first plane of this format is the grey image that motion detection reads.
        configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange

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
        alertsOnMotion = false
        panel?.orderOut(nil)
        panel?.contentView = nil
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
        guard let image = sampleBuffer.imageBuffer else { return }
        nonisolated(unsafe) let frame = image
        MainActor.assumeIsolated { pinnedView?.show(frame) }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: any Error) {
        Task { @MainActor in stop(stream, because: error) }
    }
}
