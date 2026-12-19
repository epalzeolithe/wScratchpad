import SwiftUI
import SwiftData

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

/// Racine du tiroir : feuille translucide aux coins arrondis, liseré coloré selon le langage.
struct DrawerRootView: View {
    @State private var state = AppState.shared
    @AppStorage(Pref.appearance) private var appearanceRaw = AppearanceMode.system.rawValue

    private var appearance: AppearanceMode { AppearanceMode(rawValue: appearanceRaw) ?? .system }
    private let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                if state.showSidebar {
                    SidebarView()
                        .frame(width: 250)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    Divider()
                }
                if let sheet = state.current {
                    SheetView(sheet: sheet)
                } else {
                    ContentUnavailableView {
                        Label("Aucune feuille", systemImage: "doc.text")
                    } description: {
                        Text("Créez une feuille avec ⌘N.")
                    } actions: {
                        Button("Nouvelle feuille") { state.newSheet() }
                    }
                }
            }
            if state.showPalette, let sheet = state.current {
                PaletteView(sheet: sheet)
                    .transition(.scale(scale: 0.97).combined(with: .opacity))
            }
            if let toast = state.toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.callout)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(.thinMaterial, in: Capsule())
                        .padding(.bottom, 40)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
        }
        .animation(.snappy(duration: 0.2), value: state.showSidebar)
        .animation(.snappy(duration: 0.18), value: state.showPalette)
        .animation(.snappy(duration: 0.2), value: state.toast)
        .background(VisualEffectBackground())
        .clipShape(shape)
        .overlay(
            shape.strokeBorder((state.current?.language.color ?? .gray).opacity(0.85), lineWidth: 1.5)
                .allowsHitTesting(false)
        )
        .ignoresSafeArea()
        .preferredColorScheme(appearance.colorScheme)
        .modelContainer(SheetStore.container)
        .dropDestination(for: URL.self) { urls, _ in
            let n = AppState.shared.importDropped(urls: urls.filter(\.isFileURL), strings: [])
            return n > 0
        }
    }
}

/// Contenu d'une feuille : barre d'outils, éditeur (+ volet pipe), barre d'état.
struct SheetView: View {
    @Bindable var sheet: Sheet
    @State private var state = AppState.shared
    @AppStorage(Pref.theme) private var themeRaw = SyntaxTheme.carbone.rawValue
    @AppStorage(Pref.fontName) private var fontName = "SF Mono"
    @AppStorage(Pref.fontSize) private var fontSize = 14.0
    @AppStorage(Pref.wrap) private var wrap = true

    private var textBinding: Binding<String> {
        Binding(get: { sheet.text }, set: { new in
            guard new != sheet.text else { return }
            sheet.text = new
            state.textChanged(sheet)
        })
    }

    private var editor: some View {
        EditorView(text: textBinding, sheetID: sheet.id, language: sheet.language,
                   theme: SyntaxTheme(rawValue: themeRaw) ?? .carbone,
                   fontName: fontName, fontSize: fontSize, wrap: wrap, proxy: state.editor)
            .overlay(alignment: .topLeading) {
                if sheet.text.isEmpty {
                    Text("Écrivez, collez ou déposez un fichier…")
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 19).padding(.top, 12)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            DrawerToolbar(sheet: sheet)
            PerforationLine(color: sheet.language.color)
            Group {
                if sheet.pipeEnabled {
                    HSplitView {
                        editor.frame(minWidth: 180)
                        PipePane(sheet: sheet).frame(minWidth: 180)
                    }
                } else {
                    editor
                }
            }
            Divider().opacity(0.5)
            StatusBarView(sheet: sheet)
        }
    }
}

/// Ligne pointillée façon bord de feuille détachable.
struct PerforationLine: View {
    var color: Color
    var body: some View {
        Rectangle()
            .stroke(color.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

struct DrawerToolbar: View {
    @Bindable var sheet: Sheet
    @State private var state = AppState.shared

    var body: some View {
        HStack(spacing: 4) {
            barButton("sidebar.left", "Barre latérale", on: state.showSidebar) { state.showSidebar.toggle() }
            if sheet.filePath != nil {
                Label(sheet.title, systemImage: "doc.badge.gearshape")
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 6)
            }
            Spacer(minLength: 8)
            if sheet.filePath != nil {
                if state.isWaiting(sheet) {
                    Button { state.finishFile(sheet, aborted: true) } label: { Text("Abandonner") }
                        .buttonStyle(.borderless).foregroundStyle(.red)
                        .help("Fermer sans enregistrer (code de sortie 1)")
                }
                Button { state.finishFile(sheet, aborted: false) } label: { Label("Terminer", systemImage: "checkmark") }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                    .help("Enregistrer dans le fichier et fermer (⌘↩)")
            }
            barButton(sheet.isPinned ? "pin.fill" : "pin", sheet.isPinned ? "Désépingler" : "Épingler", on: sheet.isPinned) {
                state.togglePin(sheet)
            }
            .symbolEffect(.bounce, value: sheet.isPinned)
            lifetimeMenu
            barButton("wand.and.stars", "Transformer (⌘K)", on: state.showPalette) { state.showPalette.toggle() }
            barButton("terminal", "Mode pipe (⌘⇧P)", on: sheet.pipeEnabled) { sheet.pipeEnabled.toggle(); state.haptic(.alignment) }
            dragHandle
            barButton("doc.on.clipboard", "Copier et fermer (⌘↩)", on: false) { state.copyAndClose() }
            barButton("gearshape", "Réglages (⌘,)", on: false) { SettingsWindowController.shared.show() }
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
    }

    private func barButton(_ icon: String, _ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .frame(width: 26, height: 24)
                .background(on ? sheet.language.color.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(label)
        .accessibilityLabel(label)
    }

    private var lifetimeMenu: some View {
        Menu {
            Picker("Durée de vie", selection: $sheet.lifetime) {
                ForEach(Lifetime.allCases) { Text($0.label).tag($0) }
            }
            Divider()
            Picker("À l'expiration", selection: Binding(get: { sheet.expiryAction }, set: { sheet.expiryAction = $0 })) {
                ForEach(ExpiryAction.allCases) { Label($0.label, systemImage: $0.icon).tag($0) }
            }
        } label: {
            Image(systemName: sheet.isPinned ? "infinity" : "hourglass")
                .frame(width: 26, height: 24)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Durée de vie de la feuille")
        .accessibilityLabel("Durée de vie")
    }

    private var dragHandle: some View {
        Image(systemName: "arrow.up.doc")
            .frame(width: 26, height: 24)
            .contentShape(Rectangle())
            .onDrag {
                NSItemProvider(contentsOf: ExportFile.temporaryFile(for: sheet)) ?? NSItemProvider(object: sheet.text as NSString)
            }
            .help("Glisser vers le Finder ou une app pour créer un fichier")
            .accessibilityLabel("Glisser la feuille comme fichier")
            .accessibilityAddTraits(.isButton)
    }
}

struct StatusBarView: View {
    var sheet: Sheet

    private var stats: (lines: Int, words: Int, chars: Int, tokens: Int) {
        let t = sheet.text
        if t.isEmpty { return (0, 0, 0, 0) }
        let lines = t.utf8.reduce(1) { $0 + ($1 == 10 ? 1 : 0) }
        let words = t.split(whereSeparator: \.isWhitespace).count
        let chars = t.count
        return (lines, words, chars, max(1, Int((Double(t.utf8.count) / 3.8).rounded(.up))))
    }

    var body: some View {
        let s = stats
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Circle().fill(sheet.language.color).frame(width: 7, height: 7)
                Text(sheet.language.label)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Langage \(sheet.language.label)")
            Text("\(s.lines) l · \(s.words) mots · \(s.chars) car. · ≈\(s.tokens) tokens")
                .accessibilityLabel("\(s.lines) lignes, \(s.words) mots, environ \(s.tokens) tokens")
            Spacer()
            TimelineView(.periodic(from: .now, by: 20)) { _ in
                Text(expiryText).accessibilityLabel(expiryText)
            }
            Text("b\(BuildInfo.build)")
                .accessibilityLabel("Build \(BuildInfo.build)")
                .help(BuildInfo.label)
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12).padding(.vertical, 5)
    }

    private var expiryText: String {
        if sheet.isTrashed { return "Dans la corbeille" }
        if sheet.isPinned { return "Fixée" }
        if sheet.isArchived { return "Archivée" }
        guard let exp = sheet.expiresAt else { return "Sans expiration" }
        let remaining = exp.timeIntervalSinceNow
        if remaining <= 0 { return "Expire…" }
        let m = Int(remaining / 60)
        let verb: String
        switch sheet.expiryAction { case .effacer: verb = "s'efface"; case .archiver: verb = "s'archive"; case .fixer: verb = "se fixe" }
        if m < 1 { return "\(verb) dans < 1 min" }
        if m < 120 { return "\(verb) dans \(m) min" }
        if m < 2880 { return "\(verb) dans \(m / 60) h" }
        return "\(verb) dans \(m / 1440) j"
    }
}
