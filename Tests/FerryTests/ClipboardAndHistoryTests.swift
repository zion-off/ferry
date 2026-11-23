import AppKit
import Testing
@testable import Ferry

@MainActor
@Suite struct ClipboardItemTests {
    private let pasteboard = NSPasteboard(name: NSPasteboard.Name("ferry-tests-\(UUID().uuidString)"))

    private func sampleImage() -> (png: Data, tiff: Data) {
        let image = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            NSColor.red.setFill()
            rect.fill()
            return true
        }
        let tiff = image.tiffRepresentation!
        return (NSBitmapImageRep(data: tiff)!.representation(using: .png, properties: [:])!, tiff)
    }

    @Test func nothingToUploadWhenEmptyOrText() {
        pasteboard.clearContents()
        #expect(ClipboardItem.current(pasteboard) == nil)
        #expect(!ClipboardItem.hasUploadable(pasteboard))

        pasteboard.setString("just text", forType: .string)
        #expect(ClipboardItem.current(pasteboard) == nil)
        #expect(!ClipboardItem.hasUploadable(pasteboard))
    }

    @Test func readsPNGAndConvertsTIFF() {
        let (png, tiff) = sampleImage()

        pasteboard.clearContents()
        pasteboard.setData(png, forType: .png)
        guard case .image(let fromPNG)? = ClipboardItem.current(pasteboard) else { Issue.record("no image"); return }
        #expect(fromPNG == png)
        #expect(ClipboardItem.hasUploadable(pasteboard))

        pasteboard.clearContents()
        pasteboard.setData(tiff, forType: .tiff)
        guard case .image(let converted)? = ClipboardItem.current(pasteboard) else { Issue.record("no image"); return }
        #expect(converted.prefix(4) == Data([0x89, 0x50, 0x4E, 0x47])) // PNG signature
    }

    @Test func copiedFilesWinOverTheirIcon() {
        let (_, tiff) = sampleImage()
        pasteboard.clearContents()
        pasteboard.writeObjects([URL(fileURLWithPath: "/etc/hosts") as NSURL])
        pasteboard.setData(tiff, forType: .tiff)

        guard case .files(let urls)? = ClipboardItem.current(pasteboard) else { Issue.record("no files"); return }
        #expect(urls.map(\.lastPathComponent) == ["hosts"])
    }

    @Test func savesImagesAsPNGFiles() throws {
        let (png, _) = sampleImage()
        let url = try ClipboardItem.saveImage(png)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(url.pathExtension == "png")
        #expect(try Data(contentsOf: url) == png)
    }
}

@MainActor
@Suite struct UploadHistoryTests {
    private func entry(_ state: Uploader.Entry.State) -> Uploader.Entry {
        Uploader.Entry(names: ["a.png"], iconType: "public.png", remotePaths: ["/home/me/uploads/a.png"],
                       config: VMConfig(host: "box"), state: state)
    }

    @Test func savesOnlyFinishedUploads() {
        let saved = Uploader.persistable([
            entry(.done), entry(.uploading), entry(.failed("nope")), entry(.deleting),
        ])
        #expect(saved.count == 2)
        #expect(saved.allSatisfy { $0.state == .done })
    }

    @Test func historySurvivesARestart() throws {
        let suite = "ferry-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let original = entry(.done)
        defaults.set(try JSONEncoder().encode([original]), forKey: Uploader.historyKey)

        let reloaded = Uploader(defaults: defaults)
        #expect(reloaded.entries == [original])
        #expect(reloaded.entries[0].config == VMConfig(host: "box")) // delete still targets that server
    }

    @Test func aFailedDropStaysFlaggedUntilAcknowledged() {
        // No server is configured in the test process, so the upload fails straight away.
        let suite = "ferry-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let uploader = Uploader(defaults: defaults)

        uploader.upload([URL(fileURLWithPath: "/etc/hosts")])
        #expect(uploader.activity == .failed("set your vm address in settings"))
        #expect(uploader.entries.first?.state == .failed("set your vm address in settings"))

        uploader.acknowledgeFailure()
        #expect(uploader.activity == nil)
        #expect(Uploader.persistable(uploader.entries).isEmpty) // failures aren't kept across restarts
    }

    @Test func titleSummarizesManyFiles() {
        var many = entry(.done)
        many.names = ["a.png", "b.png", "c.png", "d.png"]
        #expect(many.title == "a.png, b.png +2 more")
        many.names = ["a.png"]
        #expect(many.title == "a.png")
    }
}
