import AppKit
import Combine
import SwiftUI

/// Sections shown in the settings sidebar. To add one: add a case, give it a title, symbol and
/// color, and return its view from `SettingsDetail`.
enum SettingsSection: String, CaseIterable, Identifiable {
    case uploads, remoteServer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .uploads: "uploads"
        case .remoteServer: "remote server"
        }
    }

    var symbol: String {
        switch self {
        case .uploads: "tray.full.fill"
        case .remoteServer: "server.rack"
        }
    }

    var color: Color {
        switch self {
        case .uploads: .blue
        case .remoteServer: .indigo
        }
    }
}

@MainActor
final class SettingsModel: ObservableObject {
    @Published var selection: SettingsSection

    init(selection: SettingsSection) {
        self.selection = selection
    }
}

/// System Settings–style window: an AppKit sidebar split view with a toolbar whose
/// sidebar-tracking separator puts the section title at the start of the content column.
@MainActor
final class SettingsWindowController: NSObject, NSToolbarDelegate {
    private let uploader: Uploader
    private let model: SettingsModel
    private var window: NSWindow?
    private var titleSubscription: AnyCancellable?

    init(uploader: Uploader) {
        self.uploader = uploader
        // Until a server is set up, that's the only thing worth looking at.
        self.model = SettingsModel(selection: VMConfig.load() == nil ? .remoteServer : .uploads)
        super.init()
    }

    func show(_ section: SettingsSection? = nil) {
        if let section { model.selection = section }
        if window == nil { window = makeWindow() }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let sidebar = NSHostingController(rootView: SettingsSidebar(model: model))
        let detail = NSHostingController(rootView: SettingsDetail(model: model, uploader: uploader))
        sidebar.sizingOptions = []
        detail.sizingOptions = []

        let split = NSSplitViewController()
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.canCollapse = false
        sidebarItem.minimumThickness = 200
        sidebarItem.maximumThickness = 200
        split.addSplitViewItem(sidebarItem)
        split.addSplitViewItem(NSSplitViewItem(viewController: detail))

        let window = NSWindow(contentViewController: split)
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.setContentSize(NSSize(width: 760, height: 520))
        window.isReleasedWhenClosed = false

        let toolbar = NSToolbar(identifier: "FerrySettingsToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.toolbarStyle = .unified

        titleSubscription = model.$selection.sink { [weak window] section in
            window?.title = section.title
        }
        window.center()
        return window
    }

    // MARK: NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        nil // only system items
    }
}
