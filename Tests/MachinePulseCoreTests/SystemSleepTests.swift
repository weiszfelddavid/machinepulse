import Testing
@testable import MachinePulseCore

struct SystemSleepTests {
    @Test func sleepIsDisabledOnlyWhenPmsetReportsIt() {
        func output(_ value: String) -> String {
            "System-wide power settings:\n SleepDisabled\t\t\(value)\nCurrently in use:\n sleep                1\n"
        }
        #expect(SystemSleep.isDisabled(pmsetOutput: output("1")))
        #expect(!SystemSleep.isDisabled(pmsetOutput: output("0")))
        #expect(!SystemSleep.isDisabled(pmsetOutput: "Currently in use:\n sleep                1\n"))
    }
}
