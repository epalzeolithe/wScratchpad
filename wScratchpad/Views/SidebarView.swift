import SwiftUI
import SwiftData

/// Historique des feuilles : Épinglées, Aujourd'hui, Archives — avec recherche plein texte et corbeille.
struct SidebarView: View {
    @State private var search = ""
    @State private var showTrash = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Rechercher", text: $search)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .accessibilityLabel("Rechercher dans les feuilles")
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("Effacer la recherche")
                }
            }
            .padding(8)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(10)

            SheetList(search: search, trash: showTrash)

            Divider().opacity(0.5)
            HStack {
                Picker("Affichage", selection: $showTrash) {
                    Text("Feuilles").tag(false)
                    Text("Corbeille").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Button { AppState.shared.newSheet(); AppState.shared.editor.focus() } label: { Image(systemName: "plus") }
                    .buttonStyle(.borderless)
                    .help("Nouvelle feuille (⌘N)")
                    .accessibilityLabel("Nouvelle feuille")
            }
            .padding(8)
        }
    }
}

private struct SheetList: View {
    @Query private var pinned: [Sheet]
    @Query private var others: [Sheet]
    @Query private var trashed: [Sheet]
    var search: String
    var trash: Bool
    @State private var state = AppState.shared

    init(search: String, trash: Bool) {
        self.search = search
        self.trash = trash
        _pinned = Query(FetchDescriptor<Sheet>(predicate: #Predicate { $0.deletedAt == nil && $0.isPinned },
                                               sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
        var d = FetchDescriptor<Sheet>(predicate: #Predicate { $0.deletedAt == nil && !$0.isPinned },
                                       sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        if search.isEmpty { d.fetchLimit = 50 }
        _others = Query(d)
        _trashed = Query(FetchDescriptor<Sheet>(predicate: #Predicate { $0.deletedAt != nil },
                                                sortBy: [SortDescriptor(\.deletedAt, order: .reverse)]))
    }

    private func match(_ list: [Sheet]) -> [Sheet] {
        search.isEmpty ? list : list.filter { $0.text.localizedStandardContains(search) }
    }

    var body: some View {
        let p = match(pinned)
        let today = match(others.filter { !$0.isArchived })
        let archives = match(others.filter { $0.isArchived })
        let t = match(trashed)
        Group {
            if trash {
                if t.isEmpty {
                    empty("trash", "Corbeille vide", "Les feuilles effacées restent récupérables 24 h.")
                } else {
                    List {
                        Section("Corbeille — récupérable 24 h") { ForEach(t) { SheetRow(sheet: $0) } }
                    }
                }
            } else if p.isEmpty && today.isEmpty && archives.isEmpty {
                if search.isEmpty {
                    empty("tray", "Aucune feuille", "Appuyez sur ⌘N ou faites `echo foo | pad` pour commencer.")
                } else {
                    ContentUnavailableView.search(text: search)
                }
            } else {
                List {
                    if !p.isEmpty { Section("Épinglées") { ForEach(p) { SheetRow(sheet: $0) } } }
                    if !today.isEmpty { Section("Aujourd'hui") { ForEach(today) { SheetRow(sheet: $0) } } }
                    if !archives.isEmpty { Section("Archives") { ForEach(archives) { SheetRow(sheet: $0) } } }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }

    private func empty(_ icon: String, _ title: String, _ detail: String) -> some View {
        ContentUnavailableView { Label(title, systemImage: icon) } description: { Text(detail) }
    }
}

private struct SheetRow: View {
    let sheet: Sheet
    @State private var state = AppState.shared

    var body: some View {
        let selected = state.current?.id == sheet.id
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle().fill(sheet.language.color).frame(width: 7, height: 7)
                Text(sheet.title)
                    .font(.system(.callout, design: .monospaced).weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if sheet.isPinned { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary) }
            }
            if !sheet.preview.isEmpty {
                Text(sheet.preview)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Text(sheet.updatedAt, format: .relative(presentation: .named))
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 3).padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? sheet.language.color.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            if sheet.isTrashed { return }
            state.setCurrent(sheet)
            state.editor.focus()
        }
        .onDrag { NSItemProvider(contentsOf: ExportFile.temporaryFile(for: sheet)) ?? NSItemProvider(object: sheet.text as NSString) }
        .contextMenu {
            if sheet.isTrashed {
                Button("Récupérer", systemImage: "arrow.uturn.backward") { state.restore(sheet) }
                Button("Supprimer définitivement", systemImage: "trash", role: .destructive) { state.deleteForever(sheet) }
            } else {
                Button(sheet.isPinned ? "Désépingler" : "Épingler", systemImage: "pin") { state.togglePin(sheet) }
                Button(sheet.isArchived ? "Désarchiver" : "Archiver", systemImage: "archivebox") { state.archive(sheet) }
                Button("Copier le texte", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(sheet.text, forType: .string)
                }
                Divider()
                Button("Mettre à la corbeille", systemImage: "trash", role: .destructive) { state.trash(sheet) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(sheet.title). \(sheet.preview)")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}
