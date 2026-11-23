import AppKit
import SwiftUI

/// Settings for the remote server (VM) that dropped files are copied to.
struct RemoteServerSettingsView: View {
    @AppStorage(VMConfig.Key.host) private var host = ""
    @AppStorage(VMConfig.Key.port) private var port = VMConfig.defaultPort
    @AppStorage(VMConfig.Key.remoteDirectory) private var remoteDirectory = VMConfig.defaultRemoteDirectory
    @AppStorage(VMConfig.Key.identityFile) private var identityFile = ""

    private enum TestState: Equatable {
        case idle, testing, success(String), failure(String)
    }
    @State private var testState = TestState.idle

    var body: some View {
        Form {
            Section {
                TextField("address", text: $host, prompt: Text("user@192.168.64.2"))
                TextField("ssh port", value: $port, format: .number.grouping(.never))
                HStack {
                    TextField("ssh key", text: $identityFile, prompt: Text("default"))
                    Button("choose…", action: chooseKey)
                }
            } header: {
                Text("connection")
            } footer: {
                Footnote("the address can be user@host or a host alias from ~/.ssh/config. key-based login is required — password prompts aren't supported. leave ssh key empty to use your ssh-agent and ~/.ssh/config.")
            }

            Section {
                TextField("upload folder", text: $remoteDirectory, prompt: Text(VMConfig.defaultRemoteDirectory))
            } header: {
                Text("file uploads")
            } footer: {
                Footnote("files dropped on the dock icon are copied here with scp, and their remote path is copied to your clipboard. the folder is created if it doesn't exist.")
            }

            Section {
                LabeledContent {
                    HStack(spacing: 8) {
                        if testState == .testing {
                            ProgressView().controlSize(.small)
                        }
                        Button("test connection", action: testConnection)
                            .disabled(currentConfig.host.isEmpty || testState == .testing)
                    }
                } label: {
                    Text("connection status")
                    testStatus
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: currentConfig) { testState = .idle }
    }

    private var currentConfig: VMConfig {
        VMConfig(host: host, port: port, remoteDirectory: remoteDirectory, identityFile: identityFile).normalized()
    }

    /// Subtitle under "connection status": the last test result, with room to wrap.
    @ViewBuilder private var testStatus: some View {
        switch testState {
        case .idle:
            Text(currentConfig.host.isEmpty ? "add an address to test the connection" : "not tested yet")
        case .testing:
            Text("connecting to \(currentConfig.host)…")
        case .success(let path):
            (Text(Image(systemName: "checkmark.circle.fill")).foregroundStyle(.green)
                + Text(" connected — uploads go to \(path)"))
                .textSelection(.enabled)
        case .failure(let message):
            (Text(Image(systemName: "xmark.octagon.fill")) + Text(" \(message)"))
                .foregroundStyle(.red)
                .textSelection(.enabled)
        }
    }

    private func testConnection() {
        let config = currentConfig
        testState = .testing
        Task {
            do {
                let path = try await VMTransfer.resolveRemoteDirectory(config)
                testState = .success(path)
            } catch {
                testState = .failure(error.localizedDescription)
            }
        }
    }

    private func chooseKey() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ssh")
        if panel.runModal() == .OK, let url = panel.url {
            identityFile = url.path
        }
    }
}
