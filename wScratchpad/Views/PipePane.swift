import SwiftUI

/// Volet pipe : le texte de la feuille passe dans une commande shell, résultat en direct.
struct PipePane: View {
    @Bindable var sheet: Sheet
    @State private var state = AppState.shared
    @State private var result: ShellResult?
    @State private var running = false
    @State private var elapsed: Double?
    @AppStorage(Pref.fontName) private var fontName = "SF Mono"
    @AppStorage(Pref.fontSize) private var fontSize = 14.0

    private static let presets: [(String, String)] = [
        ("Joli JSON", "jq ."), ("Clés JSON", "jq 'keys'"), ("Trier / dédoublonner", "sort -u"),
        ("Compter les lignes", "wc -l"), ("Remplacer (sed)", "sed 's/foo/bar/g'"),
        ("MAJUSCULES", "tr a-z A-Z"), ("Colonnes", "column -t"), ("Python", "python3 -c 'import sys; print(sys.stdin.read().upper())'"),
    ]

    private struct Key: Equatable { var text: String; var cmd: String }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right.2").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Commande (jq, sed, script…)", text: $sheet.pipeCommand)
                    .textFieldStyle(.plain)
                    .font(.system(.callout, design: .monospaced))
                    .accessibilityLabel("Commande shell")
                Menu {
                    ForEach(Self.presets, id: \.1) { p in Button(p.0) { sheet.pipeCommand = p.1 } }
                } label: { Image(systemName: "list.bullet") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Commandes prédéfinies")
                if running { ProgressView().controlSize(.small) }
                Button {
                    if let out = result?.output, result?.status == 0 {
                        state.editor.replace(out, wholeText: true)
                        state.haptic(.levelChange)
                        state.showToast("Résultat réinjecté")
                    }
                } label: { Label("Réinjecter", systemImage: "arrow.uturn.left") }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .disabled(result == nil || result?.status != 0 || result?.timedOut == true)
                    .help("Remplacer la feuille par le résultat")
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            Divider().opacity(0.5)
            ScrollView([.vertical, .horizontal]) {
                VStack(alignment: .leading, spacing: 6) {
                    if let r = result {
                        if !r.output.isEmpty || r.status == 0 {
                            Text(r.output.isEmpty ? "(sortie vide)" : r.output)
                                .foregroundStyle(r.output.isEmpty ? .tertiary : .primary)
                        }
                        if r.timedOut {
                            errorBox("Délai de 5 s dépassé — commande interrompue.")
                        } else if !r.error.isEmpty || r.status != 0 {
                            errorBox(r.error.isEmpty ? "Code de sortie \(r.status)" : r.error)
                        }
                    } else {
                        Text("Le résultat s'affiche ici.").foregroundStyle(.tertiary)
                    }
                }
                .font(EditorView.font(name: fontName, size: max(11, fontSize - 1)).asSwiftUI)
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let e = elapsed, result != nil {
                HStack {
                    Text(result?.status == 0 ? "✓ \(Int(e * 1000)) ms" : "✗ \(Int(e * 1000)) ms")
                    Spacer()
                    Text("limite 5 s")
                }
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.bottom, 4)
            }
        }
        .background(.black.opacity(0.04))
        .task(id: Key(text: sheet.text, cmd: sheet.pipeCommand)) { await run() }
    }

    private func errorBox(_ msg: String) -> some View {
        Text(msg)
            .foregroundStyle(Color.red.opacity(0.85))
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityLabel("Erreur : \(msg)")
    }

    private func run() async {
        let cmd = sheet.pipeCommand.trimmingCharacters(in: .whitespaces)
        guard !cmd.isEmpty else { result = nil; return }
        try? await Task.sleep(for: .milliseconds(300))
        if Task.isCancelled { return }
        running = true
        let start = Date()
        let r = await ShellRunner.run(cmd, input: sheet.text)
        if Task.isCancelled { return }
        elapsed = Date().timeIntervalSince(start)
        result = r
        running = false
    }
}

extension NSFont {
    var asSwiftUI: Font { Font(self as CTFont) }
}
