import Foundation

/// Copies files to the VM with the system `ssh`/`scp` (key-based auth, no prompts).
enum VMTransfer {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Uploads files/folders into the configured remote folder and returns their absolute remote paths.
    static func upload(_ files: [URL], to config: VMConfig) async throws -> [String] {
        let directory = try await resolveRemoteDirectory(config)
        let destination = "\(config.host):\(directory.hasSuffix("/") ? directory : directory + "/")"

        let result = try await run("/usr/bin/scp",
                                   sshOptions(config) + ["-P", String(config.port), "-r", "--"]
                                       + files.map(\.path) + [destination])
        guard result.status == 0 else {
            throw Failure(message: errorMessage(from: result, tool: "scp"))
        }

        return files.map { directory == "/" ? "/\($0.lastPathComponent)" : "\(directory)/\($0.lastPathComponent)" }
    }

    /// Deletes previously uploaded paths from the VM (`rm -rf`). Only accepts absolute paths at
    /// least two levels deep, so a bad entry can never wipe something like `/` or `/home`.
    static func delete(_ paths: [String], on config: VMConfig) async throws {
        guard !paths.isEmpty, paths.allSatisfy(isSafeToDelete) else {
            throw Failure(message: "refusing to delete an unexpected path")
        }
        let command = "rm -rf -- " + paths.map(shellQuote).joined(separator: " ")
        let result = try await run("/usr/bin/ssh",
                                   sshOptions(config) + ["-p", String(config.port), config.host, command])
        guard result.status == 0 else {
            throw Failure(message: errorMessage(from: result, tool: "ssh"))
        }
    }

    static func isSafeToDelete(_ path: String) -> Bool {
        let components = path.split(separator: "/")
        return path.hasPrefix("/")
            && components.count >= 2
            && !components.contains(".") && !components.contains("..")
            && !path.contains(where: \.isNewline)
    }

    /// Creates the remote folder if needed and returns its absolute path (resolves `~`).
    static func resolveRemoteDirectory(_ config: VMConfig) async throws -> String {
        let dir = remoteShellPath(config.remoteDirectory)
        let command = "mkdir -p \(dir) && cd \(dir) && pwd"
        let result = try await run("/usr/bin/ssh",
                                   sshOptions(config) + ["-p", String(config.port), config.host, command])
        guard result.status == 0 else {
            throw Failure(message: errorMessage(from: result, tool: "ssh"))
        }
        // Use the last line in case shell startup files print anything.
        let path = result.stdout
            .split(whereSeparator: \.isNewline)
            .last
            .map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        guard path.hasPrefix("/") else {
            throw Failure(message: "couldn't resolve remote folder \(config.remoteDirectory)")
        }
        return path
    }

    // MARK: Helpers

    static func sshOptions(_ config: VMConfig) -> [String] {
        var options = [
            "-o", "BatchMode=yes",                    // never hang on a password prompt
            "-o", "ConnectTimeout=10",
            "-o", "ServerAliveInterval=15",
            "-o", "ServerAliveCountMax=3",
            "-o", "StrictHostKeyChecking=accept-new", // trust a new VM on first connect
        ]
        if !config.identityFile.isEmpty {
            options += ["-i", (config.identityFile as NSString).expandingTildeInPath,
                        "-o", "IdentitiesOnly=yes"]
        }
        return options
    }

    /// Quotes a path for the remote shell, keeping a leading `~` expandable.
    static func remoteShellPath(_ path: String) -> String {
        if path == "~" { return "\"$HOME\"" }
        if path.hasPrefix("~/") { return "\"$HOME\"/" + shellQuote(String(path.dropFirst(2))) }
        return shellQuote(path)
    }

    static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func errorMessage(from result: CommandResult, tool: String) -> String {
        let lines = result.stderr
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("Warning: Permanently added") && !$0.hasPrefix("**") }
        return lines.last ?? "\(tool) failed with exit code \(result.status)"
    }

    struct CommandResult {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    private final class DataBox: @unchecked Sendable {
        var data = Data()
    }

    static func run(_ executable: String, _ arguments: [String]) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                let out = Pipe(), err = Pipe()
                process.standardOutput = out
                process.standardError = err
                process.standardInput = FileHandle.nullDevice

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                // Drain both pipes concurrently so neither can fill up and block the child.
                let errBox = DataBox()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global().async {
                    errBox.data = err.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                let outData = out.fileHandleForReading.readDataToEndOfFile()
                group.wait()
                process.waitUntilExit()

                continuation.resume(returning: CommandResult(
                    status: process.terminationStatus,
                    stdout: String(decoding: outData, as: UTF8.self),
                    stderr: String(decoding: errBox.data, as: UTF8.self)
                ))
            }
        }
    }
}
