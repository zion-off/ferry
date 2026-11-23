import AppKit
import UniformTypeIdentifiers

/// Runs uploads to the VM, copies the resulting remote paths to the clipboard, and keeps the
/// history shown in Settings (finished uploads survive a restart so they can still be deleted).
@MainActor
final class Uploader: ObservableObject {
    struct Entry: Codable, Identifiable, Equatable {
        enum State: Codable, Equatable {
            case uploading
            case done
            case deleting
            case failed(String)
        }

        var id = UUID()
        var date = Date()
        var names: [String]
        /// Type identifier of the first item, for its icon (the file may be gone by the time it's shown).
        var iconType: String
        var remotePaths: [String] = []
        /// The server the files went to, so deleting still targets it if settings change later.
        var config: VMConfig?
        var state: State
        /// Set when deleting from the VM failed; the entry stays listed.
        var deleteError: String?

        var host: String { config?.host ?? "" }

        var title: String {
            let shown = names.prefix(2).joined(separator: ", ")
            return names.count > 2 ? "\(shown) +\(names.count - 2) more" : shown
        }
    }

    /// What the menu bar indicator shows.
    enum Activity: Equatable {
        case uploading(Int)
        case succeeded
        case failed(String)
    }

    static let historyKey = "uploads.history"
    static let historyLimit = 50

    @Published private(set) var entries: [Entry] = [] {
        didSet { Self.save(entries, to: defaults) }
    }
    @Published private var banner: Activity?

    /// Called when an upload can't start because the server isn't configured.
    var onNeedsConfiguration: (() -> Void)?

    private let defaults: UserDefaults
    private var bannerTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.historyKey),
           let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = saved
        }
    }

    var activity: Activity? {
        let running = entries.filter { $0.state == .uploading }.count
        return running > 0 ? .uploading(running) : banner
    }

    // MARK: Uploading

    /// Uploads files and folders. `temporary` files are deleted locally once the upload is over.
    func upload(_ files: [URL], temporary: Bool = false) {
        guard !files.isEmpty else { return }
        let iconType = (try? files[0].resourceValues(forKeys: [.contentTypeKey]))?.contentType?.identifier
            ?? UTType.data.identifier
        func cleanUp() {
            if temporary { files.forEach { try? FileManager.default.removeItem(at: $0) } }
        }

        guard let config = VMConfig.load() else {
            let message = "set your vm address in settings"
            insert(Entry(names: files.map(\.lastPathComponent), iconType: iconType, state: .failed(message)))
            fail(message)
            cleanUp()
            onNeedsConfiguration?()
            return
        }

        let entry = Entry(names: files.map(\.lastPathComponent), iconType: iconType, config: config, state: .uploading)
        insert(entry)

        Task {
            defer { cleanUp() }
            do {
                let paths = try await VMTransfer.upload(files, to: config)
                update(entry.id) {
                    $0.remotePaths = paths
                    $0.state = .done
                }
                copyToClipboard(paths)
                flashSuccess()
            } catch {
                update(entry.id) { $0.state = .failed(error.localizedDescription) }
                fail(error.localizedDescription)
            }
        }
    }

    /// Uploads whatever is on the clipboard: copied files, or an image (saved as a PNG first).
    func uploadClipboard() {
        switch ClipboardItem.current() {
        case .files(let urls):
            upload(urls)
        case .image(let png):
            guard let url = try? ClipboardItem.saveImage(png) else {
                fail("couldn't read the image on the clipboard")
                return
            }
            upload([url], temporary: true)
        case nil:
            NSSound.beep()
        }
    }

    // MARK: History

    func copyPaths(of entry: Entry) {
        guard entry.state == .done else { return }
        copyToClipboard(entry.remotePaths)
    }

    /// Deletes the entry's files from the VM, then removes it from the list.
    func deleteFromServer(_ entry: Entry) {
        guard entry.state == .done, let config = entry.config else { return }
        update(entry.id) {
            $0.state = .deleting
            $0.deleteError = nil
        }
        let paths = entry.remotePaths
        Task {
            do {
                try await VMTransfer.delete(paths, on: config)
                entries.removeAll { $0.id == entry.id }
            } catch {
                update(entry.id) {
                    $0.state = .done
                    $0.deleteError = error.localizedDescription
                }
            }
        }
    }

    /// Removes an entry from the list without touching the VM.
    func remove(_ entry: Entry) {
        guard entry.state != .uploading, entry.state != .deleting else { return }
        entries.removeAll { $0.id == entry.id }
    }

    /// Clears the list (the files stay on the VM). Uploads still running are kept.
    func clearFinished() {
        entries.removeAll { $0.state != .uploading && $0.state != .deleting }
    }

    func acknowledgeFailure() {
        if case .failed = banner { banner = nil }
    }

    // MARK: Persistence

    /// Only finished uploads are saved. One that was mid-delete when the app quit is still there.
    static func persistable(_ entries: [Entry]) -> [Entry] {
        entries.compactMap { entry in
            switch entry.state {
            case .done:
                return entry
            case .deleting:
                var kept = entry
                kept.state = .done
                return kept
            case .uploading, .failed:
                return nil
            }
        }
    }

    private static func save(_ entries: [Entry], to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(persistable(entries)) {
            defaults.set(data, forKey: historyKey)
        }
    }

    // MARK: Private

    private func insert(_ entry: Entry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.historyLimit { entries.removeLast(entries.count - Self.historyLimit) }
    }

    private func update(_ id: UUID, _ change: (inout Entry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        change(&entries[index])
    }

    private func copyToClipboard(_ paths: [String]) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(paths.joined(separator: "\n"), forType: .string)
    }

    /// A brief ✓ in the menu bar. Never replaces a failure that hasn't been looked at yet.
    private func flashSuccess() {
        if case .failed = banner { return }
        banner = .succeeded
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, self?.banner == .succeeded else { return }
            self?.banner = nil
        }
    }

    /// A ⚠ in the menu bar that stays until it's clicked, so a failed drop never goes unnoticed.
    private func fail(_ message: String) {
        bannerTask?.cancel()
        banner = .failed(message)
    }
}
