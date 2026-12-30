import AppKit
import MachinePulseCore
import SwiftUI

struct PulsePopover: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings
    @State private var selectedSection: MachineSectionFilter = .overview
    /// `nil` means This Mac; the panel returns to it each time it opens.
    @State private var selectedDeviceID: String?

    init(model: AppModel) {
        self.model = model
        #if DEBUG
            if let previewSection = ProcessInfo.processInfo.environment["MACHINEPULSE_PREVIEW_SECTION"]
                .flatMap(MachineSectionFilter.init(rawValue:))
            {
                _selectedSection = State(initialValue: previewSection)
            }
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(spacing: 10) {
                    if let error = model.sleepError {
                        InlineMessage(
                            symbol: "cup.and.saucer",
                            title: "Sleep setting unchanged",
                            detail: error,
                            color: .orange
                        )
                    }
                    if let error = model.pinnedWindow.error {
                        InlineMessage(
                            symbol: "pin.slash",
                            title: "Window not pinned",
                            detail: error,
                            color: .orange
                        )
                    }
                    if let error = model.discoveryError {
                        InlineMessage(
                            symbol: "network.slash",
                            title: "Tailnet unavailable",
                            detail: error,
                            color: .orange
                        )
                    } else if model.devices.isEmpty {
                        InlineMessage(
                            symbol: "hourglass",
                            title: "Looking for machines",
                            detail: "MachinePulse is waiting for Tailscale discovery.",
                            color: .secondary
                        )
                    }
                    if model.enabledDevices.isEmpty,
                        selectedSection == .overview || selectedSection == .vitals
                    {
                        onboarding
                    }
                    if let device = selectedDevice {
                        DeviceCard(
                            model: model,
                            device: device,
                            machines: machines,
                            selectedDeviceID: $selectedDeviceID,
                            selectedSection: $selectedSection,
                            showsDetails: sectionGap(for: device) == nil
                        )
                        .id(device.id)
                        if let gap = sectionGap(for: device) {
                            InlineMessage(symbol: gap.symbol, title: gap.title, detail: gap.detail, color: .secondary)
                        }
                    }
                }
                .padding(12)
            }
            // Legacy (inset) scroll bars would narrow the card exactly when its
            // content overflows; hiding the indicator keeps the width fixed.
            .scrollIndicators(.hidden)
            Divider()
            footer
        }
        .frame(width: 400, height: panelHeight)
        .background(.regularMaterial)
        .animation(reduceMotion ? nil : .snappy, value: panelHeight)
        .onAppear {
            selectedDeviceID = nil
            Task { await model.readSleepState() }
            Task { await model.refreshNow() }
        }
    }

    private var selectedDevice: MachineDevice? {
        machines.first { $0.id == selectedDeviceID } ?? machines.first
    }

    private var panelHeight: CGFloat {
        guard let device = selectedDevice, model.preferences[device.id]?.isEnabled == true,
            sectionGap(for: device) == nil
        else { return min(560, availablePanelHeight) }
        switch selectedSection {
        case .overview:
            return min(760, availablePanelHeight)
        case .vitals:
            return min(880, availablePanelHeight)
        case .displays:
            return min(680, availablePanelHeight)
        case .workloads:
            return min(700, availablePanelHeight)
        case .storage:
            return min(860, availablePanelHeight)
        }
    }

    private var availablePanelHeight: CGFloat {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouseLocation) } ?? NSScreen.main
        return max(320, (screen?.visibleFrame.height ?? 720) - 20)
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(model.aggregateState.color.opacity(0.15))
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(model.aggregateState.color)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text("MachinePulse")
                        .font(.headline)
                    Text(model.aggregateSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if model.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Refreshing machine status")
                } else {
                    Button {
                        Task { await model.refreshNow() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.plain)
                    .help("Refresh now")
                    .accessibilityLabel("Refresh now")
                }
            }

            Picker("Machine section", selection: $selectedSection) {
                ForEach(MachineSectionFilter.allCases) { section in
                    Label(section.title, systemImage: section.systemImage)
                        .tag(section)
                        .accessibilityLabel("Show \(section.title)")
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Machine sections")
            .accessibilityValue(selectedSection.title)
        }
        .padding(12)
    }

    private var onboarding: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Choose what matters", systemImage: "checklist")
                .font(.subheadline.weight(.semibold))
            Text(
                model.devices.isEmpty
                    ? "Connect Tailscale to discover machines, then choose which ones affect health."
                    : "Click Monitor below, or click the machine name to pick another machine. Presence checks or full metrics use your existing system access."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
    }

    private func sectionGap(for device: MachineDevice) -> (symbol: String, title: String, detail: String)? {
        guard model.preferences[device.id]?.isEnabled == true else { return nil }
        switch selectedSection {
        case .overview, .vitals:
            return nil
        case .displays:
            if device.isLocal, model.localDisplayControls.preferences.showsControls { return nil }
            return device.isLocal
                ? ("display", "Display controls are off", "Turn them on in Settings.")
                : (
                    "display", "Displays are for This Mac",
                    "XDR Boost works on the displays of the Mac that runs MachinePulse."
                )
        case .workloads:
            if model.supportsWorkloads(device) || model.supportsAgentSessions(device) { return nil }
            return (
                "network", "No workloads",
                "Workloads need full metrics on a Linux machine, or the agents plugin on this machine."
            )
        case .storage:
            if model.supportsStorage(device) { return nil }
            return (
                "internaldrive", "No storage scan", "Storage needs full metrics with an SSH target for this machine."
            )
        }
    }

    /// This Mac, then monitored machines with recent problems first, then the rest.
    private var machines: [MachineDevice] {
        model.devices.sorted { lhs, rhs in
            let leftGroup = sortGroup(for: lhs)
            let rightGroup = sortGroup(for: rhs)
            if leftGroup != rightGroup { return leftGroup < rightGroup }

            if leftGroup < 3 {
                let leftProblem = latestProblemDate(for: lhs)
                let rightProblem = latestProblemDate(for: rhs)
                if leftProblem != rightProblem {
                    if let leftProblem, let rightProblem { return leftProblem > rightProblem }
                    return leftProblem != nil
                }
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private func sortGroup(for device: MachineDevice) -> Int {
        if device.isLocal { return 0 }
        guard let preference = model.preferences[device.id], preference.isEnabled else { return 3 }
        return preference.mode == .deep ? 1 : 2
    }

    private func latestProblemDate(for device: MachineDevice) -> Date? {
        if let report = model.reports[device.id], report.state != .healthy {
            return report.evaluatedAt
        }
        return model.incidents[device.id]?.first?.updatedAt
    }

    private var footer: some View {
        HStack {
            if let lastRefresh = model.lastRefresh {
                Text("Updated \(RelativeTime.phrase(since: lastRefresh))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Button("Settings…") { openSettings() }
                .buttonStyle(.plain)
            Divider().frame(height: 12)
            Button("Quit") {
                model.prepareToQuit()
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}

private struct InlineMessage: View {
    let symbol: String
    let title: String
    let detail: String
    let color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption.weight(.semibold))
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}
