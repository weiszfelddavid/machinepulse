import Foundation
import MachinePulseCore
import Testing

@Suite("Popover presentation")
struct PopoverPresentationTests {
    @Test("Recovered incidents remain featured for five minutes")
    func recoveredIncidentVisibility() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000_000)
        let issue = HealthIssue(
            id: "io-pressure",
            kind: .diskPressure,
            state: .warning,
            title: "Storage contention",
            explanation: "Storage wait is elevated."
        )
        var incident = HealthIncident(
            issue: issue,
            deviceID: "server",
            at: now.addingTimeInterval(-600)
        )
        incident.resolve(at: now.addingTimeInterval(-300))

        #expect(FeaturedIncidentPolicy.select(from: [incident], at: now)?.id == incident.id)
        #expect(
            FeaturedIncidentPolicy.select(
                from: [incident],
                at: now.addingTimeInterval(1)
            ) == nil
        )
    }

    @Test("Active incidents remain featured regardless of age")
    func activeIncidentVisibility() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000_000)
        let issue = HealthIssue(
            id: "cpu-pressure",
            kind: .cpu,
            state: .warning,
            title: "CPU contention",
            explanation: "CPU wait is elevated."
        )
        let incident = HealthIncident(
            issue: issue,
            deviceID: "server",
            at: now.addingTimeInterval(-86_400)
        )

        #expect(FeaturedIncidentPolicy.select(from: [incident], at: now)?.id == incident.id)
    }

    @Test("The most severe active incident leads, ties go to the oldest, recovered ones to the latest")
    func featuredIncidentOrdering() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000_000)
        func incident(_ state: HealthState, startedAgo: TimeInterval, endedAgo: TimeInterval? = nil) -> HealthIncident {
            var incident = HealthIncident(
                issue: HealthIssue(id: "cpu", kind: .cpu, state: state, title: "CPU is busy", explanation: ""),
                deviceID: "server",
                at: now.addingTimeInterval(-startedAgo)
            )
            if let endedAgo { incident.resolve(at: now.addingTimeInterval(-endedAgo)) }
            return incident
        }
        let olderWarning = incident(.warning, startedAgo: 600)
        let newerCritical = incident(.critical, startedAgo: 60)
        let oldestCritical = incident(.critical, startedAgo: 900)
        let recoveredEarlier = incident(.critical, startedAgo: 900, endedAgo: 240)
        let recoveredLater = incident(.warning, startedAgo: 600, endedAgo: 30)

        #expect(FeaturedIncidentPolicy.select(from: [olderWarning, newerCritical], at: now)?.id == newerCritical.id)
        #expect(FeaturedIncidentPolicy.select(from: [newerCritical, oldestCritical], at: now)?.id == oldestCritical.id)
        #expect(
            FeaturedIncidentPolicy.select(from: [recoveredLater, recoveredEarlier], at: now)?.id == recoveredLater.id)
        #expect(FeaturedIncidentPolicy.select(from: [recoveredEarlier, olderWarning], at: now)?.id == olderWarning.id)
    }
}
