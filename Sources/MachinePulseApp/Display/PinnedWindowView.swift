import AppKit
import MachinePulseCore

/// The live picture. A drag moves the panel; a click shows the real window.
/// With motion alerts on, the border blinks red after a movement and is
/// steady orange when the picture stops.
final class PinnedWindowView: NSView {
    private static let analysisInterval = 0.2
    private static let alertSeconds = 10.0
    private static let frozenSeconds = 5.0

    private let processID: pid_t?
    private var detector = MotionDetector()
    private var blinkTimer: Timer?
    private var lastFrame = 0.0
    private var lastAnalysis = 0.0
    private var lastMotion = -Double.infinity

    init(processID: pid_t?) {
        self.processID = processID
        super.init(frame: .zero)
        wantsLayer = true
        layer?.contentsGravity = .resizeAspect
        layer?.backgroundColor = .black
        layer?.cornerRadius = 10
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    var motionAccessory: NSTitlebarAccessoryViewController {
        let title = "Blink when something moves"
        let button = NSButton(
            image: NSImage(systemSymbolName: "figure.walk.motion", accessibilityDescription: title) ?? NSImage(),
            target: self,
            action: #selector(toggleMotionAlerts)
        )
        button.setButtonType(.pushOnPushOff)
        button.bezelStyle = .accessoryBarAction
        button.toolTip = title
        button.setAccessibilityLabel(title)
        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = button
        accessory.layoutAttribute = .trailing
        return accessory
    }

    func show(_ image: CVPixelBuffer) {
        layer?.contents = CVPixelBufferGetIOSurface(image)?.takeUnretainedValue()
        let now = CACurrentMediaTime()
        lastFrame = now
        guard blinkTimer != nil, now - lastAnalysis >= Self.analysisInterval else { return }
        lastAnalysis = now
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let luma = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { return }
        let grid = MotionDetector.grid(
            luma: luma.assumingMemoryBound(to: UInt8.self),
            width: CVPixelBufferGetWidthOfPlane(image, 0),
            height: CVPixelBufferGetHeightOfPlane(image, 0),
            bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        )
        if detector.detectsMotion(in: grid, at: now) { lastMotion = now }
    }

    @objc private func toggleMotionAlerts(_ button: NSButton) {
        stopMotionAlerts()
        // This bezel ignores contentTintColor, so the symbol carries the color.
        button.symbolConfiguration = button.state == .on ? .init(paletteColors: [.systemRed]) : nil
        guard button.state == .on else { return }
        detector = MotionDetector()
        blinkTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateBorder() }
        }
    }

    private func stopMotionAlerts() {
        blinkTimer?.invalidate()
        blinkTimer = nil
        lastMotion = -.infinity
        layer?.borderWidth = 0
    }

    private func updateBorder() {
        let now = CACurrentMediaTime()
        let isFrozen = now - lastFrame > Self.frozenSeconds
        let isBlinkOn = now - lastMotion < Self.alertSeconds && layer?.borderWidth == 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.borderColor = (isFrozen ? NSColor.systemOrange : .systemRed).cgColor
        layer?.borderWidth = isFrozen || isBlinkOn ? 5 : 0
        CATransaction.commit()
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { stopMotionAlerts() }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) { window?.performDrag(with: event) }
    override func mouseUp(with event: NSEvent) {
        guard event.clickCount == 1, let processID else { return }
        NSRunningApplication(processIdentifier: processID)?.activate()
    }
}
