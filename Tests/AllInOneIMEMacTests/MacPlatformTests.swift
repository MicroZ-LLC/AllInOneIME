import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac

struct MacPlatformTests {
    var mac: Platform {
        var platform = Platform.mac
        platform.secrets = .inMemory()
        return platform
    }

    @Test func programsGoThroughTheMacsLauncher() throws {
        let launcher = try #require(Platform.mac.processes as? MacProcessLauncher)
        #expect(launcher.canLaunch)
        #expect(launcher.environment == ShellEnvironment.current)
        #expect(launcher.loginEnvironment == ShellEnvironment.login)
        for program in ["/usr/bin/python3", "/usr/bin/git", "/bin/sh"].map(URL.init(fileURLWithPath:)) {
            #expect(launcher.isRunnable(program)
                == (!DeveloperTools.isStandIn(program) || DeveloperTools.installed(in: DeveloperTools.folders)))
        }
    }

    @Test func aProgramGetsTheLoginShellsPath() async throws {
        let command = CustomCommand(name: "path", type: .run, argv: ["/usr/bin/printenv", "PATH"])
        let path = try await Platform.$override.withValue(mac) {
            var text = ""
            for try await update in CommandRunner.run(command, input: "") where update.isFinal { text = update.rawText }
            return text
        }
        #expect(path == ShellEnvironment.current["PATH"])
    }

    @Test func keysFromTheLoginShell() throws {
        let (name, value) = try #require(ShellEnvironment.login.first { $0.key == "PATH" },
            "the login shell gave no PATH in \(ShellEnvironment.loginReadTimeout) s")
        Platform.$override.withValue(mac) {
            #expect(APIKeys.load(account: "test-\(UUID().uuidString)", variables: ["NO_SUCH_VARIABLE_HERE", name]) == value)
            #expect(CommandRunner.isInstalled("sh", path: "/bin"))
            #expect(CommandRunner.isInstalled("python3", path: "/usr/bin")
                == (FileManager.default.isExecutableFile(atPath: "/usr/bin/python3") && DeveloperTools.installed(in: DeveloperTools.folders)))
        }
    }
}

struct LoginShellTimeoutTests {
    @Test(arguments: [
        (nil, 10.0), ("60", 60), ("2.5", 2.5), ("0", 10), ("-1", 10), ("abc", 10), ("", 10),
    ] as [(String?, TimeInterval)])
    func theTimeoutIsTheEnvironmentsElseTheInputMethods(_ given: String?, _ expected: TimeInterval) {
        #expect(ShellEnvironment.loginTimeout == 10)
        let environment = given.map { ["ALLINONEIME_LOGIN_SHELL_TIMEOUT": $0] } ?? ["PATH": "/bin"]
        #expect(ShellEnvironment.loginReadTimeout(environment) == expected)
    }
}

struct MacPlatformKeysTests {
    @Test func withoutTheEntitlementKeysStayInTheLoginKeychain() {
        #expect(!APIKeys.Keychain.processIsEntitled)
        #expect(KeySync.system == nil)
        #expect(Platform.mac.secrets.kind == .legacy)
    }
}

struct KeychainGroupTests {
    @Test func theMakefilesGroupIsTheCoresAccessGroup() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let makefile = try String(contentsOf: root.appendingPathComponent("Makefile"), encoding: .utf8)
        let lines = makefile.split(separator: "\n")
        func value(_ name: String) -> String? {
            lines.first { $0.split(separator: " ").first.map(String.init) == name }?
                .split(separator: "=", maxSplits: 1).last.map { $0.trimmingCharacters(in: .whitespaces) }
        }
        let team = try #require(value("TEAM_ID"), "no TEAM_ID in the Makefile")
        let line = try #require(value("KEYCHAIN_GROUPS"), "no KEYCHAIN_GROUPS in the Makefile")
        let groups = line.replacingOccurrences(of: "$(TEAM_ID)", with: team).split(separator: " ").map(String.init)
        #expect(groups == [KeySync.accessGroup], "KEYCHAIN_GROUPS in the Makefile (\(line)) isn't KeySync.accessGroup")
    }
}
