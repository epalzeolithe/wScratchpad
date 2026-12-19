import SwiftUI

/// Palette de transformations (⌘K) avec aperçu avant/après.
struct PaletteView: View {
    @Bindable var sheet: Sheet
    @State private var state = AppState.shared
    @State private var query = ""
    @State private var selectedID = "sort-asc"
    @State private var scripts = CustomScript.load()
    @State private var target = ""
    @State private var hasSelection = false
    @State private var pattern = ""
    @State private var replacement = ""
    @State private var after = ""
    @State private var errorText: String?
    @State private var busy = false
    @State private var adding = false
    @State private var newName = ""
    @State private var newCommand = ""
    @FocusState private var focused: Bool

    private var all: [Transform] { Transform.all(scripts: scripts) }
    private var filtered: [Transform] {
        guard !query.isEmpty else { return all }
        return all.filter { $0.name.localizedStandardContains(query) || $0.keywords.localizedStandardContains(query) }
    }
    private var selected: Transform? { filtered.first { $0.id == selectedID } ?? filtered.first }

    private struct Key: Equatable { var id: String; var text: String; var p: String; var r: String }

    var body: some View {
        ZStack {
            Color.black.opacity(0.18).onTapGesture { state.showPalette = false }
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "wand.and.stars").foregroundStyle(sheet.language.color)
                    TextField("Transformer… (trier, json, base64, casse, regex)", text: $query)
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .focused($focused)
                        .onSubmit(apply)
                        .onKeyPress(.upArrow) { move(-1); return .handled }
                        .onKeyPress(.downArrow) { move(1); return .handled }
                        .accessibilityLabel("Rechercher une transformation")
                    Text(hasSelection ? "Sélection" : "Feuille entière")
                        .font(.caption).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
                .padding(12)
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(filtered) { t in
                                HStack(spacing: 8) {
                                    Image(systemName: t.icon).frame(width: 20).foregroundStyle(.secondary)
                                    Text(t.name)
                                    Spacer()
                                    if t.script != nil { Text("script").font(.caption2).foregroundStyle(.secondary) }
                                }
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(t.id == selected?.id ? sheet.language.color.opacity(0.22) : .clear,
                                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .contentShape(Rectangle())
                                .onTapGesture { selectedID = t.id; focused = true }
                                .id(t.id)
                                .accessibilityAddTraits(t.id == selected?.id ? [.isButton, .isSelected] : .isButton)
                            }
                            if filtered.isEmpty {
                                Text("Aucune transformation — ajoutez votre script ci-dessous.")
                                    .foregroundStyle(.secondary).padding()
                            }
                        }
                        .padding(6)
                    }
                    .frame(height: 170)
                    .onChange(of: selected?.id) { _, id in if let id { withAnimation(.snappy) { proxy.scrollTo(id) } } }
                }
                if selected?.needsRegex == true {
                    HStack {
                        TextField("Motif (regex)", text: $pattern).accessibilityLabel("Motif regex")
                        Image(systemName: "arrow.right").foregroundStyle(.secondary)
                        TextField("Remplacement ($1…)", text: $replacement).accessibilityLabel("Remplacement")
                    }
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.callout, design: .monospaced))
                    .padding(.horizontal, 12).padding(.bottom, 8)
                }
                Divider()
                HStack(alignment: .top, spacing: 8) {
                    previewBox("Avant", target, isError: false)
                    previewBox(errorText == nil ? "Après" : "Erreur", errorText ?? after, isError: errorText != nil)
                }
                .padding(10)
                Divider()
                HStack {
                    Button { adding.toggle() } label: { Label("Ajouter un script", systemImage: "plus") }
                        .buttonStyle(.borderless)
                    Spacer()
                    if busy { ProgressView().controlSize(.small) }
                    Button("Annuler") { close() }.keyboardShortcut(.cancelAction)
                    Button("Appliquer") { apply() }
                        .buttonStyle(.borderedProminent)
                        .disabled(errorText != nil || busy || selected == nil)
                }
                .padding(10)
                if adding {
                    HStack {
                        TextField("Nom", text: $newName).frame(width: 120)
                        TextField("Commande (ex. tr a-z A-Z)", text: $newCommand)
                            .font(.system(.callout, design: .monospaced))
                        Button("Enregistrer") { addScript() }.disabled(newName.isEmpty || newCommand.isEmpty)
                    }
                    .textFieldStyle(.roundedBorder)
                    .padding([.horizontal, .bottom], 10)
                }
            }
            .frame(maxWidth: 560)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator))
            .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
            .padding(16)
        }
        .onAppear {
            let sel = state.editor.selectedText
            hasSelection = sel != nil
            target = sel ?? sheet.text
            focused = true
        }
        .task(id: Key(id: selected?.id ?? "", text: target, p: pattern, r: replacement)) { await preview() }
        .onChange(of: query) { _, _ in if let f = filtered.first, !filtered.contains(where: { $0.id == selectedID }) { selectedID = f.id } }
    }

    private func previewBox(_ title: String, _ text: String, isError: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(isError ? Color.red.opacity(0.8) : .secondary)
            ScrollView {
                Text(text.isEmpty ? " " : String(text.prefix(2000)))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(isError ? Color.red.opacity(0.85) : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(height: 96)
            .padding(6)
            .background((isError ? Color.red.opacity(0.07) : Color.primary.opacity(0.05)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func move(_ d: Int) {
        let list = filtered
        guard !list.isEmpty else { return }
        let i = list.firstIndex { $0.id == selected?.id } ?? 0
        selectedID = list[max(0, min(list.count - 1, i + d))].id
        state.haptic(.alignment)
    }

    private func preview() async {
        guard let t = selected else { after = ""; errorText = nil; return }
        errorText = nil
        if let script = t.script {
            busy = true
            let r = await ShellRunner.run(script.command, input: target)
            if Task.isCancelled { return }
            busy = false
            if r.timedOut { errorText = "Délai de 5 s dépassé" }
            else if r.status != 0 { errorText = r.error.isEmpty ? "Code de sortie \(r.status)" : r.error }
            else { after = r.output }
            return
        }
        do {
            after = t.needsRegex ? try Transform.regexReplace(target, pattern: pattern, replacement: replacement) : try t.run(target)
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func apply() {
        guard let t = selected, errorText == nil, !busy else { return }
        state.editor.replace(after, wholeText: !hasSelection)
        state.haptic(.levelChange)
        state.showToast("Appliqué : \(t.name)")
        close()
    }

    private func close() {
        state.showPalette = false
        DispatchQueue.main.async { state.editor.focus() }
    }

    private func addScript() {
        scripts.append(CustomScript(name: newName, command: newCommand))
        CustomScript.save(scripts)
        selectedID = "script-\(scripts.last!.id)"
        newName = ""; newCommand = ""; adding = false
        query = ""
    }
}
