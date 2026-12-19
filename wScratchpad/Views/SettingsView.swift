import SwiftUI
import ServiceManagement
import Carbon.HIToolbox

@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = "Réglages de wScratchpad"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.level = .floating   // reste au-dessus du tiroir (flottant)
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("Général", systemImage: "gearshape") }
            AppearanceSettings().tabItem { Label("Apparence", systemImage: "paintpalette") }
            CommandSettings().tabItem { Label("Commande pad", systemImage: "terminal") }
            ScriptSettings().tabItem { Label("Scripts", systemImage: "curlybraces") }
            AboutSettings().tabItem { Label("À propos", systemImage: "info.circle") }
        }
        .frame(width: 520, height: 420)
    }
}

private struct GeneralSettings: View {
    @AppStorage(Pref.edge) private var edge = ScreenEdge.right.rawValue
    @AppStorage(Pref.defaultLifetime) private var lifetime = Lifetime.uneHeure.rawValue
    @AppStorage(Pref.defaultAction) private var action = ExpiryAction.effacer.rawValue
    @AppStorage(Pref.hideOnResign) private var hideOnResign = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("Tiroir") {
                HotKeyRecorder()
                Picker("Bord de l'écran", selection: $edge) {
                    ForEach(ScreenEdge.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Toggle("Masquer quand on clique ailleurs", isOn: $hideOnResign)
            }
            Section("Nouvelles feuilles") {
                Picker("Durée de vie", selection: $lifetime) {
                    ForEach(Lifetime.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Picker("À l'expiration", selection: $action) {
                    ForEach(ExpiryAction.allCases) { Text($0.label).tag($0.rawValue) }
                }
                Text("Une feuille non épinglée est effacée après sa durée de vie, mais reste récupérable 24 h dans la corbeille.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Ouvrir à la connexion", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                        catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                    }
            }
        }
        .formStyle(.grouped)
    }
}

private struct HotKeyRecorder: View {
    @AppStorage(Pref.hotKeyCode) private var code = kVK_Space
    @AppStorage(Pref.hotKeyMods) private var mods = optionKey
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        LabeledContent("Raccourci global") {
            HStack {
                Button(recording ? "Tapez le raccourci…" : HotKeyManager.label(code: code, mods: mods)) { toggle() }
                    .frame(minWidth: 140)
                    .accessibilityLabel("Raccourci global : \(HotKeyManager.label(code: code, mods: mods))")
                Button("Rétablir") { set(kVK_Space, optionKey) }
                    .disabled(code == kVK_Space && mods == optionKey)
            }
        }
        .onDisappear { stop() }
    }

    private func toggle() { recording ? stop() : start() }

    private func start() {
        recording = true
        HotKeyManager.shared.unregister()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == UInt16(kVK_Escape) { stop(); return nil }
            let m = HotKeyManager.carbonMods(e.modifierFlags.intersection(.deviceIndependentFlagsMask))
            let isF = HotKeyManager.fKeys.contains(Int(e.keyCode))
            guard m & (cmdKey | optionKey | controlKey) != 0 || isF else { NSSound.beep(); return nil }
            set(Int(e.keyCode), m)
            return nil
        }
    }

    private func set(_ c: Int, _ m: Int) {
        code = c; mods = m
        stop()
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        HotKeyManager.shared.registerFromPreferences()
    }
}

private struct AppearanceSettings: View {
    @AppStorage(Pref.appearance) private var appearance = AppearanceMode.system.rawValue
    @AppStorage(Pref.theme) private var theme = SyntaxTheme.carbone.rawValue
    @AppStorage(Pref.fontName) private var fontName = "SF Mono"
    @AppStorage(Pref.fontSize) private var fontSize = 14.0
    @AppStorage(Pref.wrap) private var wrap = true

    private let fonts = ["SF Mono", "Menlo", "Monaco", "Courier New", "Andale Mono"].filter { $0 == "SF Mono" || NSFont(name: $0, size: 12) != nil }

    var body: some View {
        Form {
            Picker("Apparence", selection: $appearance) {
                ForEach(AppearanceMode.allCases) { Text($0.label).tag($0.rawValue) }
            }
            Picker("Thème de coloration", selection: $theme) {
                ForEach(SyntaxTheme.allCases) { Text($0.label).tag($0.rawValue) }
            }
            Picker("Police à chasse fixe", selection: $fontName) {
                ForEach(fonts, id: \.self) { Text($0).tag($0) }
            }
            Stepper(value: $fontSize, in: 10...28, step: 1) { Text("Taille : \(Int(fontSize)) pt") }
            Toggle("Retour à la ligne automatique", isOn: $wrap)
            Section("Aperçu") {
                Text("func tiroir(bord: Edge) -> Sheet {\n    return Sheet(\"Bonjour\", 42) // note\n}")
                    .font(.system(size: fontSize, design: .monospaced))
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .formStyle(.grouped)
    }
}

private struct CommandSettings: View {
    @State private var message = ""
    @State private var pathConfigured = CommandSettings.profileFiles.contains { CommandSettings.contains(marker, in: $0) }
    private static let marker = "# wScratchpad: pad"
    private var marker: String { Self.marker }
    /// Fichiers de profil du shell à compléter (zsh par défaut sur macOS ; bash si présent).
    private static var profileFiles: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var files = [home.appendingPathComponent(".zshrc")]
        let bash = home.appendingPathComponent(".bash_profile")
        if FileManager.default.fileExists(atPath: bash.path) { files.append(bash) }
        return files
    }
    private static func contains(_ marker: String, in url: URL) -> Bool {
        ((try? String(contentsOf: url, encoding: .utf8)) ?? "").contains(marker)
    }
    private var linkURL: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/pad") }
    private var padPath: String { Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("pad").path }
    private var installed: Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: linkURL.path)) == padPath
    }

    var body: some View {
        Form {
            Section("Installation") {
                LabeledContent("Binaire") { Text(padPath).font(.caption).textSelection(.enabled).lineLimit(2) }
                HStack {
                    Button(installed ? "Réinstaller dans ~/.local/bin" : "Installer dans ~/.local/bin") { install() }
                    Button("Copier la commande pour /usr/local/bin") { copy("sudo ln -sf '\(padPath)' /usr/local/bin/pad") }
                }
                HStack {
                    Button(pathConfigured ? "PATH déjà configuré" : "Ajouter pad au PATH du terminal") { addToPath() }
                        .disabled(pathConfigured)
                    if pathConfigured { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true) }
                }
                if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
                Text("Le bouton ajoute ~/.local/bin au PATH dans ~/.zshrc (et ~/.bash_profile s'il existe). Ouvrez ensuite un nouveau terminal.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Utilisation") {
                Text("""
                echo foo | pad          envoyer du texte dans un tiroir
                pad -o                  récupérer le contenu
                pad open fichier        ouvrir un fichier
                export EDITOR="pad -w"  éditeur pour git, crontab…
                """)
                .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                Button("Copier la ligne EDITOR") { copy("export EDITOR=\"pad -w\"") }
                Text("La commande parle à l'app via un socket local (sans réseau) et la lance si elle est fermée.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func install() {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: linkURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.removeItem(at: linkURL)
            try fm.createSymbolicLink(atPath: linkURL.path, withDestinationPath: padPath)
            message = "Installé : \(linkURL.path)"
        } catch { message = "Échec : \(error.localizedDescription)" }
    }

    /// Installe le lien `pad` si besoin, puis ajoute (une seule fois) ~/.local/bin au PATH des profils shell.
    private func addToPath() {
        if !installed { install() }
        let block = "\n\(marker)\nexport PATH=\"$HOME/.local/bin:$PATH\"\n"
        var failed: String?
        for file in Self.profileFiles where !Self.contains(marker, in: file) {
            do {
                let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
                try (old + block).write(to: file, atomically: true, encoding: .utf8)
            } catch { failed = file.lastPathComponent }
        }
        pathConfigured = Self.profileFiles.contains { Self.contains(marker, in: $0) }
        message = failed.map { "Échec d'écriture dans \($0)" } ?? "PATH mis à jour : ouvrez un nouveau terminal, puis tapez « pad -v »."
    }

    private func copy(_ s: String) {
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string)
        message = "Copié dans le presse-papiers."
    }
}

private struct ScriptSettings: View {
    @State private var scripts = CustomScript.load()

    var body: some View {
        VStack(alignment: .leading) {
            Text("Scripts de transformation : le texte est envoyé sur l'entrée standard, la sortie remplace le texte (⌘K).")
                .font(.caption).foregroundStyle(.secondary).padding([.horizontal, .top])
            List {
                ForEach($scripts) { $s in
                    HStack {
                        TextField("Nom", text: $s.name).frame(width: 140)
                        TextField("Commande", text: $s.command).font(.system(.body, design: .monospaced))
                        Button { scripts.removeAll { $0.id == s.id } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).accessibilityLabel("Supprimer le script")
                    }
                }
                if scripts.isEmpty {
                    ContentUnavailableView("Aucun script", systemImage: "curlybraces", description: Text("Ajoutez par exemple « tr a-z A-Z » ou « jq -S . »."))
                }
            }
            HStack {
                Spacer()
                Button("Ajouter un script", systemImage: "plus") { scripts.append(CustomScript(name: "Nouveau script", command: "cat")) }
            }.padding([.horizontal, .bottom])
        }
        .onChange(of: scripts) { _, new in CustomScript.save(new) }
    }
}

private struct AboutSettings: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 84, height: 84)
            Text("wScratchpad").font(.title.bold())
            Text("Le tiroir à texte instantané").foregroundStyle(.secondary)
            Text(BuildInfo.label).font(.callout.monospacedDigit())
            if let d = BuildInfo.date { Text("Compilé le \(d.formatted(date: .long, time: .shortened))").font(.caption).foregroundStyle(.secondary) }
            Text("Schéma d'URL : wscratchpad://").font(.caption.monospaced()).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
