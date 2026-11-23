import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let uploader = Uploader()
    private lazy var settings = SettingsWindowController(uploader: uploader)
    private var indicator: MenuBarIndicator?

    /// A drop on the Dock icon of an app that isn't running delivers the files before
    /// `applicationDidFinishLaunching`, so everything an upload touches is set up here.
    func applicationWillFinishLaunching(_ notification: Notification) {
        uploader.onNeedsConfiguration = { [weak self] in self?.showSettings(.remoteServer) }
        indicator = MenuBarIndicator(uploader: uploader) { [weak self] in
            self?.uploader.acknowledgeFailure()
            self?.showSettings(.uploads)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()

        // Launched to open files (a drop on the Dock icon): stay out of the way, unless the
        // server isn't set up yet.
        let isPlainLaunch = notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool ?? true
        if isPlainLaunch || VMConfig.load() == nil {
            showSettings()
        }
    }

    // MARK: Dock

    /// Files dropped on the Dock icon (or opened with the app).
    func application(_ application: NSApplication, open urls: [URL]) {
        uploader.upload(urls.filter(\.isFileURL))
    }

    /// Right-click menu on the Dock icon. Rebuilt every time it's shown, so the item's
    /// enabled state reflects what's on the clipboard right now.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let item = NSMenuItem(title: "upload from clipboard", action: #selector(uploadClipboard), keyEquivalent: "")
        item.target = self
        item.isEnabled = ClipboardItem.hasUploadable()
        menu.addItem(item)
        return menu
    }

    /// Clicking the Dock icon while no window is open shows settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showSettings() }
        return false
    }

    // MARK: Actions

    @objc private func uploadClipboard() {
        uploader.uploadClipboard()
    }

    @objc private func openSettings() {
        showSettings()
    }

    private func showSettings(_ section: SettingsSection? = nil) {
        settings.show(section)
    }

    // MARK: Menu

    /// The standard menus: ⌘, ⌘H ⌘Q ⌘W ⌘M, and copy/paste in the settings text fields.
    private func installMainMenu() {
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "hide ferry", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "hide others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "quit ferry", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let editMenu = NSMenu(title: "edit")
        editMenu.addItem(withTitle: "undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "redo", action: Selector(("redo:")), keyEquivalent: "z")
            .keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "select all", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let windowMenu = NSMenu(title: "window")
        windowMenu.addItem(withTitle: "minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let mainMenu = NSMenu()
        for submenu in [appMenu, editMenu, windowMenu] {
            let item = NSMenuItem()
            item.submenu = submenu
            mainMenu.addItem(item)
        }
        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }
}
