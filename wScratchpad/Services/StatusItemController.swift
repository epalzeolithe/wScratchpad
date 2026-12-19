import AppKit

/// Zone de dépôt posée sur le bouton de la barre des menus.
final class StatusDropView: NSView {
    weak var button: NSStatusBarButton?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .string])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func mouseDown(with event: NSEvent) { button?.performClick(nil) }
    override func rightMouseDown(with event: NSEvent) { button?.performClick(nil) }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        let urls = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        let strings = urls.isEmpty ? [pb.string(forType: .string)].compactMap { $0 } : []
        let n = MainActor.assumeIsolated { AppState.shared.importDropped(urls: urls, strings: strings) }
        return n > 0
    }
}

/// Icône de la barre des menus : dernières feuilles, création rapide, dépôt.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    static let shared = StatusItemController()
    private var item: NSStatusItem!

    func install() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        if let b = item.button {
            b.image = NSImage(systemSymbolName: "note.text", accessibilityDescription: "wScratchpad")
            b.setAccessibilityLabel("wScratchpad")
            b.toolTip = "wScratchpad — déposez un fichier ou du texte ici"
            let drop = StatusDropView(frame: b.bounds)
            drop.autoresizingMask = [.width, .height]
            drop.button = b
            b.addSubview(drop)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let d = UserDefaults.standard
        let hk = HotKeyManager.label(code: d.integer(forKey: Pref.hotKeyCode), mods: d.integer(forKey: Pref.hotKeyMods))
        menu.addItem(withTitle: "Ouvrir le tiroir (\(hk))", action: #selector(openDrawer), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Nouvelle feuille", action: #selector(newSheet), keyEquivalent: "").target = self
        menu.addItem(.separator())
        let header = NSMenuItem(title: "Dernières feuilles", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        let recents = AppState.shared.recent(8)
        if recents.isEmpty {
            let e = NSMenuItem(title: "Aucune feuille", action: nil, keyEquivalent: ""); e.isEnabled = false; menu.addItem(e)
        }
        for s in recents {
            let mi = NSMenuItem(title: String(s.title.prefix(48)), action: #selector(openSheet(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = s.id
            mi.image = NSImage(systemSymbolName: s.isPinned ? "pin.fill" : "doc.text", accessibilityDescription: nil)
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Réglages…", action: #selector(openSettings), keyEquivalent: "").target = self
        let v = NSMenuItem(title: BuildInfo.label, action: nil, keyEquivalent: ""); v.isEnabled = false
        menu.addItem(v)
        menu.addItem(withTitle: "Quitter wScratchpad", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }

    @objc private func openDrawer() { DrawerController.shared.show() }
    @objc private func newSheet() { AppState.shared.newSheet(); DrawerController.shared.show() }
    @objc private func openSettings() { SettingsWindowController.shared.show() }
    @objc private func openSheet(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID, let s = AppState.shared.sheet(id: id) else { return }
        AppState.shared.setCurrent(s)
        DrawerController.shared.show()
    }
}
