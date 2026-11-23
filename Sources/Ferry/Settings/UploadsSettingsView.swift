import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The list of uploads: copy a path again, or delete the files from the VM.
struct UploadsSettingsView: View {
    @ObservedObject var uploader: Uploader

    var body: some View {
        if uploader.entries.isEmpty {
            ContentUnavailableView {
                Label("no uploads yet", systemImage: "tray")
            } description: {
                Text("drop files on ferry's dock icon, or right-click it and choose upload from clipboard.")
            }
        } else {
            Form {
                Section {
                    ForEach(uploader.entries) { entry in
                        UploadRow(entry: entry, uploader: uploader)
                    }
                } footer: {
                    HStack(alignment: .top, spacing: 16) {
                        Footnote("the remote path of each upload is copied to your clipboard when it finishes. clearing the list doesn't delete anything on the vm.")
                        Spacer(minLength: 0)
                        Button("clear list", action: uploader.clearFinished)
                    }
                }
            }
            .formStyle(.grouped)
        }
    }
}

private struct UploadRow: View {
    let entry: Uploader.Entry
    @ObservedObject var uploader: Uploader
    @State private var copied = false
    @State private var confirmingDelete = false

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(for: UTType(entry.iconType) ?? .data))
                .resizable()
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .lineLimit(1)
                    .truncationMode(.middle)
                subtitle
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)
            trailing
        }
        .confirmationDialog("delete from \(entry.host)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("delete", role: .destructive) { uploader.deleteFromServer(entry) }
            Button("cancel", role: .cancel) {}
        } message: {
            Text("\(entry.title) will be permanently deleted from the vm. this can't be undone.")
        }
    }

    @ViewBuilder private var subtitle: some View {
        switch entry.state {
        case .uploading:
            Text("uploading to \(entry.host)…").foregroundStyle(.secondary)
        case .deleting:
            Text("deleting from \(entry.host)…").foregroundStyle(.secondary)
        case .done:
            if let error = entry.deleteError {
                Text("couldn't delete: \(error)").foregroundStyle(.red)
            } else {
                Text(pathSummary)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
            }
        case .failed(let message):
            Text(message).foregroundStyle(.red)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch entry.state {
        case .uploading, .deleting:
            ProgressView().controlSize(.small)
        case .done:
            HStack(spacing: 4) {
                Button(action: copy) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .frame(width: 18)
                }
                .help("copy path")
                Button { confirmingDelete = true } label: {
                    Image(systemName: "trash")
                        .frame(width: 18)
                }
                .help("delete from \(entry.host)")
            }
            .buttonStyle(.borderless)
        case .failed:
            Button { uploader.remove(entry) } label: {
                Image(systemName: "xmark")
                    .frame(width: 18)
            }
            .buttonStyle(.borderless)
            .help("remove from list")
        }
    }

    private var pathSummary: String {
        guard let first = entry.remotePaths.first else { return "" }
        return entry.remotePaths.count == 1 ? first : "\(first) +\(entry.remotePaths.count - 1) more"
    }

    private func copy() {
        uploader.copyPaths(of: entry)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}
