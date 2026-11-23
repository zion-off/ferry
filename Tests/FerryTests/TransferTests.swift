import Foundation
import Testing
@testable import Ferry

@Suite struct VMConfigTests {
    private func defaults(_ values: [String: Any]) -> UserDefaults {
        let suite = "ferry-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        for (key, value) in values { defaults.set(value, forKey: key) }
        return defaults
    }

    @Test func isNilUntilAHostIsSet() {
        #expect(VMConfig.load(from: defaults([:])) == nil)
        #expect(VMConfig.load(from: defaults([VMConfig.Key.host: "   "])) == nil)
    }

    @Test func fillsInDefaultsAndTrims() {
        let config = VMConfig.load(from: defaults([VMConfig.Key.host: "  me@box \n"]))
        #expect(config == VMConfig(host: "me@box"))
        #expect(config?.port == 22)
        #expect(config?.remoteDirectory == "~/uploads")
    }

    @Test func fallsBackToTheDefaultPortWhenOutOfRange() {
        let config = VMConfig.load(from: defaults([VMConfig.Key.host: "box", VMConfig.Key.port: 70000]))
        #expect(config?.port == 22)
    }
}

@Suite struct VMTransferTests {
    @Test func keepsTildeExpandableButQuotesTheRest() {
        #expect(VMTransfer.remoteShellPath("~") == "\"$HOME\"")
        #expect(VMTransfer.remoteShellPath("~/my uploads") == "\"$HOME\"/'my uploads'")
        #expect(VMTransfer.remoteShellPath("/srv/it's") == "'/srv/it'\\''s'")
    }

    @Test func quotesSingleQuotes() {
        #expect(VMTransfer.shellQuote("a'b") == "'a'\\''b'")
    }

    @Test func onlyDeletesPathsThatAreDeepEnough() {
        #expect(VMTransfer.isSafeToDelete("/home/me/uploads/a.png"))
        #expect(VMTransfer.isSafeToDelete("/tmp/x"))
        for unsafe in ["/", "/home", "relative/path", "/tmp/../etc", "/tmp/./x", "/tmp/a\n/etc", ""] {
            #expect(!VMTransfer.isSafeToDelete(unsafe), "\(unsafe.debugDescription) should be refused")
        }
    }

    @Test func refusesToDeleteAnUnsafePathWithoutConnecting() async {
        await #expect(throws: VMTransfer.Failure.self) {
            try await VMTransfer.delete(["/"], on: VMConfig(host: "never-contacted.invalid"))
        }
    }

    @Test func passesTheKeyAndPortOptionsOnlyWhenSet() {
        #expect(!VMTransfer.sshOptions(VMConfig(host: "box")).contains("-i"))
        let options = VMTransfer.sshOptions(VMConfig(host: "box", identityFile: "/k/id"))
        #expect(options.contains("/k/id"))
        #expect(options.contains("IdentitiesOnly=yes"))
    }
}
