import Foundation

/// `pmset disablesleep` keeps this Mac awake with the lid closed, which a
/// power assertion cannot do. Reading it needs no privilege; changing it runs
/// through `sudo -n`, so it works only with a sudoers rule for these exact
/// commands and never asks for a password.
public enum SystemSleep {
    private static let pmset = "/usr/bin/pmset"

    public static func isDisabled() async throws -> Bool {
        try await isDisabled(pmsetOutput: CommandRunner.run(executable: pmset, arguments: ["-g"]).outputString)
    }

    public static func setDisabled(_ disabled: Bool) async throws {
        do {
            _ = try await CommandRunner.run(
                executable: "/usr/bin/sudo",
                arguments: ["-n", pmset, "-a", "disablesleep", disabled ? "1" : "0"]
            )
        } catch let error as CommandExecutionError where error.message.contains("password is required") {
            throw SystemSleepError.needsSudoRule
        }
    }

    static func isDisabled(pmsetOutput: String) -> Bool {
        pmsetOutput.split(separator: "\n").contains { line in
            line.split(whereSeparator: \.isWhitespace) == ["SleepDisabled", "1"]
        }
    }
}

public enum SystemSleepError: LocalizedError {
    case needsSudoRule

    public var errorDescription: String? {
        "Add the sudo rule from the README to let MachinePulse change sleep."
    }
}
