import AppKit

/// Something on the clipboard that can be uploaded: copied files, or image data.
enum ClipboardItem {
    case files([URL])
    case image(png: Data)

    /// Copied files win over images, since Finder also puts a file's icon on the clipboard.
    static func current(_ pasteboard: NSPasteboard = .general) -> ClipboardItem? {
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            return .files(urls)
        }
        if let png = pasteboard.data(forType: .png) {
            return .image(png: png)
        }
        if let tiff = pasteboard.data(forType: .tiff),
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            return .image(png: png)
        }
        return nil
    }

    /// Cheap check (no image conversion) for enabling the Dock menu item.
    static func hasUploadable(_ pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            || pasteboard.availableType(from: [.png, .tiff]) != nil
    }

    /// Writes clipboard image data to a temporary PNG so it can be uploaded like any file.
    static func saveImage(_ png: Data) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ferry-clipboard", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let url = directory.appendingPathComponent("clipboard-\(formatter.string(from: Date())).png")
        try png.write(to: url, options: .atomic)
        return url
    }
}
