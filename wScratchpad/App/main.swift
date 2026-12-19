import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)   // agent : pas d'icône dans le Dock
    withExtendedLifetime(delegate) { app.run() }
}
