import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Pref.register()
        AppState.shared.start()
        DrawerController.shared.prepare()
        buildMenu()
        StatusItemController.shared.install()
        HotKeyManager.shared.registerFromPreferences()
        PadServer.shared.start()
        if !UserDefaults.standard.bool(forKey: "launchedBefore") {
            UserDefaults.standard.set(true, forKey: "launchedBefore")
            DrawerController.shared.show()   // première ouverture : montrer le tiroir
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        DrawerController.shared.show()
        return true
    }

    /// Schéma d'URL `wscratchpad://` : ouvre la fenêtre principale (le tiroir). Chemin et paramètres facultatifs.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme?.lowercased() == "wscratchpad" {
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let host = (url.host ?? "").lowercased()
            let query = Dictionary((comps?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
            switch host {
            case "new": AppState.shared.newSheet(text: query["text"] ?? "")
            case "settings": SettingsWindowController.shared.show(); continue
            default: if let t = query["text"], !t.isEmpty { AppState.shared.newSheet(text: t) }
            }
            DrawerController.shared.show()
        }
        if urls.contains(where: { $0.scheme?.lowercased() == "wscratchpad" }) == false { DrawerController.shared.show() }
    }

    // MARK: - Menu principal

    private func item(_ title: String, _ action: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = [.command], target: AnyObject? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        i.target = target ?? self
        return i
    }

    private func buildMenu() {
        let main = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) {
            let top = NSMenuItem(); main.addItem(top)
            let m = NSMenu(title: title); m.items = items; top.submenu = m
        }
        add("wScratchpad", [
            item("À propos de wScratchpad", #selector(about)),
            .separator(),
            item("Réglages…", #selector(settings), ","),
            .separator(),
            item("Quitter wScratchpad", #selector(NSApplication.terminate(_:)), "q", target: NSApp),
        ])
        add("Fichier", [
            item("Nouvelle feuille", #selector(newSheet), "n"),
            item("Copier et fermer", #selector(copyClose), "\r"),
            item("Fermer le tiroir", #selector(closeDrawer), "w"),
            .separator(),
            item("Enregistrer dans le fichier", #selector(saveFile), "s"),
            item("Exporter vers un fichier…", #selector(exportFile), "e"),
            item("Abandonner l'édition", #selector(abort), "w", [.command, .shift]),
        ])
        add("Édition", [
            item("Annuler", Selector(("undo:")), "z", target: nil),
            item("Rétablir", Selector(("redo:")), "z", [.command, .shift], target: nil),
            .separator(),
            item("Couper", #selector(NSText.cut(_:)), "x", target: nil),
            item("Copier", #selector(NSText.copy(_:)), "c", target: nil),
            item("Coller", #selector(NSText.paste(_:)), "v", target: nil),
            item("Tout sélectionner", #selector(NSText.selectAll(_:)), "a", target: nil),
            .separator(),
            findItem(),
        ])
        add("Transformer", [
            item("Palette de transformations…", #selector(palette), "k"),
            item("Mode pipe", #selector(pipe), "p", [.command, .shift]),
            .separator(),
            item("Épingler la feuille", #selector(pin), "d"),
            item("Archiver la feuille", #selector(archive), "a", [.command, .shift]),
            item("Mettre à la corbeille", #selector(trash), "\u{8}", [.command, .shift]),
        ])
        add("Présentation", [
            item("Afficher la barre latérale", #selector(sidebar), "\\"),
        ])
        NSApp.mainMenu = main
    }

    private func findItem() -> NSMenuItem {
        let i = NSMenuItem(title: "Rechercher…", action: #selector(NSTextView.performFindPanelAction(_:)), keyEquivalent: "f")
        i.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        return i
    }

    @objc private func about() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "wScratchpad",
            .applicationVersion: BuildInfo.version,
            .version: BuildInfo.build,
        ])
    }
    @objc private func settings() { SettingsWindowController.shared.show() }
    @objc private func newSheet() { AppState.shared.newSheet() }
    @objc private func copyClose() { AppState.shared.copyAndClose() }
    @objc private func closeDrawer() { DrawerController.shared.hide() }
    @objc private func saveFile() {
        if let s = AppState.shared.current {
            if s.filePath != nil { AppState.shared.saveFile(s) } else { exportFile() }
        }
    }
    @objc private func abort() {
        if let s = AppState.shared.current, s.filePath != nil { AppState.shared.finishFile(s, aborted: true) }
    }
    @objc private func exportFile() {
        guard let s = AppState.shared.current else { return }
        let p = NSSavePanel()
        p.nameFieldStringValue = ExportFile.suggestedName(for: s)
        p.begin { r in
            guard r == .OK, let url = p.url else { return }
            try? s.text.write(to: url, atomically: true, encoding: .utf8)
        }
    }
    @objc private func palette() { AppState.shared.showPalette.toggle() }
    @objc private func pipe() { if let s = AppState.shared.current { s.pipeEnabled.toggle() } }
    @objc private func pin() { if let s = AppState.shared.current { AppState.shared.togglePin(s) } }
    @objc private func archive() { if let s = AppState.shared.current { AppState.shared.archive(s) } }
    @objc private func trash() { if let s = AppState.shared.current { AppState.shared.trash(s) } }
    @objc private func sidebar() { AppState.shared.showSidebar.toggle() }
}

enum ExportFile {
    static func suggestedName(for s: Sheet) -> String {
        if let p = s.filePath { return (p as NSString).lastPathComponent }
        let base = s.title.components(separatedBy: CharacterSet(charactersIn: "/:\\?*\"<>|")).joined(separator: "-")
        return (base.isEmpty ? "feuille" : String(base.prefix(40))) + "." + s.language.fileExtension
    }

    /// Écrit la feuille dans un fichier temporaire (pour un glisser-déposer vers le Finder ou une autre app).
    static func temporaryFile(for s: Sheet) -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wScratchpad-drag", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(suggestedName(for: s))
        try? s.text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
