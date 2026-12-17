import Foundation

public enum MachineSectionFilter: String, CaseIterable, Identifiable, Sendable {
    case overview
    case vitals
    case displays
    case workloads
    case storage

    public var id: Self { self }

    public var title: String {
        switch self {
        case .overview: "Overview"
        case .vitals: "Vitals"
        case .displays: "Displays"
        case .workloads: "Workloads"
        case .storage: "Storage"
        }
    }
}

public enum FeaturedIncidentPolicy {
    public static let recoveredVisibilityDuration: TimeInterval = 5 * 60

    public static func select(
        from incidents: [HealthIncident],
        at now: Date = Date()
    ) -> HealthIncident? {
        let active = incidents.filter(\.isActive).sorted {
            if $0.currentState != $1.currentState { return $0.currentState > $1.currentState }
            return $0.startedAt < $1.startedAt
        }
        if let activeIncident = active.first { return activeIncident }

        return
            incidents
            .filter { incident in
                guard let endedAt = incident.endedAt else { return false }
                let age = now.timeIntervalSince(endedAt)
                return age >= 0 && age <= recoveredVisibilityDuration
            }
            .max { lhs, rhs in
                (lhs.endedAt ?? .distantPast) < (rhs.endedAt ?? .distantPast)
            }
    }
}
