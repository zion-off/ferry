import Foundation

/// Connection settings for the VM, stored in UserDefaults (edited in Settings).
struct VMConfig: Codable, Equatable {
    enum Key {
        static let host = "vm.host"
        static let port = "vm.port"
        static let remoteDirectory = "vm.remoteDirectory"
        static let identityFile = "vm.identityFile"
    }

    static let defaultPort = 22
    static let defaultRemoteDirectory = "~/uploads"

    /// `user@host`, `host`, or an alias from ~/.ssh/config.
    var host: String
    var port: Int = defaultPort
    var remoteDirectory: String = defaultRemoteDirectory
    /// Optional path to a private key. Empty = use ssh defaults / agent / ~/.ssh/config.
    var identityFile: String = ""

    /// Returns nil until a host has been configured.
    static func load(from defaults: UserDefaults = .standard) -> VMConfig? {
        let host = trimmed(defaults.string(forKey: Key.host))
        guard !host.isEmpty else { return nil }
        return VMConfig(
            host: host,
            port: defaults.object(forKey: Key.port) as? Int ?? defaultPort,
            remoteDirectory: trimmed(defaults.string(forKey: Key.remoteDirectory)),
            identityFile: trimmed(defaults.string(forKey: Key.identityFile))
        ).normalized()
    }

    func normalized() -> VMConfig {
        var c = self
        c.host = Self.trimmed(host)
        c.remoteDirectory = Self.trimmed(remoteDirectory)
        if c.remoteDirectory.isEmpty { c.remoteDirectory = Self.defaultRemoteDirectory }
        c.identityFile = Self.trimmed(identityFile)
        if !(1...65535).contains(c.port) { c.port = Self.defaultPort }
        return c
    }

    var displayDestination: String { "\(host):\(remoteDirectory)" }

    private static func trimmed(_ s: String?) -> String {
        (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
