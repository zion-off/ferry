import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate // weak reference; `delegate` stays alive because run() never returns
    app.setActivationPolicy(.regular) // Dock icon: files are dropped on it
    app.run()
}
