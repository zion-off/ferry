import AppKit
import Combine

/// A temporary menu bar item (next to Wi-Fi, Bluetooth, …) that exists only while there's
/// something to show: a spinner during uploads, then a ✓ for a moment, or a ⚠ after a failure
/// that stays until clicked. Clicking it opens the uploads list in Settings.
@MainActor
final class MenuBarIndicator: NSObject {
    private let uploader: Uploader
    private let onClick: () -> Void
    private var item: NSStatusItem?
    private var subscription: AnyCancellable?
    private var spinTimer: Timer?
    private var frame = 0

    init(uploader: Uploader, onClick: @escaping () -> Void) {
        self.uploader = uploader
        self.onClick = onClick
        super.init()
        // objectWillChange fires before the change lands; hop to the next turn to read the result.
        subscription = uploader.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.render() } }
    }

    private func render() {
        guard let activity = uploader.activity else {
            removeItem()
            return
        }
        guard let button = ensureItem().button else { return }

        switch activity {
        case .uploading(let count):
            startSpinning()
            button.image = SpinnerFrames.all[frame]
            button.toolTip = count == 1 ? "uploading…" : "uploading \(count) items…"
        case .succeeded:
            stopSpinning()
            button.image = symbol("checkmark.circle", "uploaded")
            button.toolTip = "uploaded — path copied to the clipboard"
        case .failed(let message):
            stopSpinning()
            button.image = symbol("exclamationmark.triangle.fill", "upload failed")
            button.toolTip = "upload failed: \(message)"
        }
    }

    private func ensureItem() -> NSStatusItem {
        if let item { return item }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        self.item = item
        return item
    }

    private func removeItem() {
        stopSpinning()
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    // MARK: Spinner

    /// The menu bar only shows an item that has an image of its own, so the spinner is drawn
    /// as a series of template images rather than a progress indicator view.
    private func startSpinning() {
        guard spinTimer == nil else { return }
        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
        RunLoop.main.add(timer, forMode: .common) // keep turning while a menu is open
        spinTimer = timer
    }

    private func stopSpinning() {
        spinTimer?.invalidate()
        spinTimer = nil
    }

    private func advance() {
        frame = (frame + 1) % SpinnerFrames.all.count
        item?.button?.image = SpinnerFrames.all[frame]
    }

    private func symbol(_ name: String, _ description: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: description)
        image?.isTemplate = true
        return image
    }

    @objc private func clicked() {
        onClick()
    }
}

/// Twelve spokes with a bright head and a fading tail, one image per step of a turn.
private enum SpinnerFrames {
    static let all: [NSImage] = (0..<12).map(makeFrame)

    private static func makeFrame(_ head: Int) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            for spoke in 0..<12 {
                let age = (head - spoke + 12) % 12
                let angle = CGFloat.pi / 2 - CGFloat(spoke) * (2 * .pi / 12) // clockwise from the top
                let from = NSPoint(x: rect.midX + cos(angle) * 4.5, y: rect.midY + sin(angle) * 4.5)
                let to = NSPoint(x: rect.midX + cos(angle) * 8, y: rect.midY + sin(angle) * 8)
                let path = NSBezierPath()
                path.move(to: from)
                path.line(to: to)
                path.lineWidth = 1.6
                path.lineCapStyle = .round
                NSColor.black.withAlphaComponent(1 - CGFloat(age) * 0.08).setStroke()
                path.stroke()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
