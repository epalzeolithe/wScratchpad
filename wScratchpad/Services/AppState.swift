import SwiftUI
import SwiftData
import AppKit

/// État central de l'app : feuille courante, panneaux ouverts, expiration, fichiers liés.
@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    var current: Sheet?
    var showPalette = false
    var showSidebar = UserDefaults.standard.bool(forKey: Pref.showSidebar) {
        didSet { UserDefaults.standard.set(showSidebar, forKey: Pref.showSidebar) }
    }
    var toast: String?
    let editor = EditorProxy()

    private var waiters: [UUID: CheckedContinuation<Bool, Never>] = [:]
    private var timer: Timer?
    private var toastTask: Task<Void, Never>?

    var context: ModelContext { SheetStore.context }

    // MARK: - Démarrage

    func start() {
        seedIfNeeded()
        sweep()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            MainActor.assumeIsolated { AppState.shared.sweep() }
        }
        restoreCurrent()
    }

    private func seedIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: Pref.seeded) else { return }
        UserDefaults.standard.set(true, forKey: Pref.seeded)
        let welcome = Sheet(text: """
        Bienvenue dans wScratchpad ✦

        Option+Espace ouvre et ferme ce tiroir, où que vous soyez.
        • ⌘K : palette de transformations (trier, JSON, base64, regex…)
        • ⌘⇧P : mode pipe (jq, sed, votre script) avec résultat en direct
        • ⌘↩ : copier et fermer — Échap : fermer sans rien perdre
        • En terminal : echo foo | pad   ·   pad -o   ·   export EDITOR="pad -w"

        Cette feuille est fixée : elle ne s'efface pas. Les autres vivent 1 h par défaut.
        """, lifetime: .illimitee, action: .fixer)
        welcome.isPinned = true
        let json = Sheet(text: #"{"nom":"wScratchpad","tiroirs":[{"bord":"droite","duree":"1 h"},{"bord":"gauche","duree":"24 h"}],"cli":true}"#, lifetime: .unJour, action: .archiver)
        json.updatedAt = .now.addingTimeInterval(-60)
        json.pipeEnabled = false
        context.insert(welcome)
        context.insert(json)
        try? context.save()
    }

    // MARK: - Feuilles

    func fetch(_ predicate: Predicate<Sheet>? = nil, limit: Int? = nil) -> [Sheet] {
        var d = FetchDescriptor<Sheet>(predicate: predicate, sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        if let limit { d.fetchLimit = limit }
        return (try? context.fetch(d)) ?? []
    }

    func recent(_ n: Int) -> [Sheet] { fetch(#Predicate { $0.deletedAt == nil }, limit: n) }

    func sheet(id: UUID) -> Sheet? { fetch(#Predicate { $0.id == id }, limit: 1).first }

    @discardableResult
    func newSheet(text: String = "", filePath: String? = nil, select: Bool = true) -> Sheet {
        let d = UserDefaults.standard
        let s = Sheet(text: text,
                      lifetime: Lifetime(rawValue: d.double(forKey: Pref.defaultLifetime)) ?? .uneHeure,
                      action: ExpiryAction(rawValue: d.string(forKey: Pref.defaultAction) ?? "") ?? .effacer,
                      filePath: filePath)
        context.insert(s)
        try? context.save()
        if select { setCurrent(s) }
        return s
    }

    func setCurrent(_ s: Sheet?) {
        current = s
        if let s { UserDefaults.standard.set(s.id.uuidString, forKey: Pref.lastSheetID) }
        showPalette = false
    }

    /// Restaure instantanément l'état précédent : dernière feuille éditée, sinon la plus récente, sinon une neuve.
    func restoreCurrent() {
        if let c = current, !c.isTrashed { return }
        if let str = UserDefaults.standard.string(forKey: Pref.lastSheetID), let id = UUID(uuidString: str),
           let s = sheet(id: id), !s.isTrashed {
            current = s
        } else if let s = recent(1).first {
            current = s
        } else {
            newSheet()
        }
    }

    func textChanged(_ s: Sheet) {
        s.touch()
        let lang = Language.detect(s.text)
        if lang.rawValue != s.languageRaw { s.languageRaw = lang.rawValue }
    }

    func togglePin(_ s: Sheet) {
        s.isPinned.toggle()
        if s.isPinned { s.isArchived = false }
        s.touch(); haptic(.levelChange)
        try? context.save()
    }

    func archive(_ s: Sheet) {
        s.isArchived.toggle()
        if s.isArchived { s.isPinned = false }
        try? context.save()
        haptic(.alignment)
        afterRemoval(of: s)
    }

    func trash(_ s: Sheet) {
        s.deletedAt = .now
        try? context.save()
        haptic(.generic)
        afterRemoval(of: s)
    }

    func restore(_ s: Sheet) {
        s.deletedAt = nil
        s.touch()
        try? context.save()
        setCurrent(s)
    }

    func deleteForever(_ s: Sheet) {
        if current?.id == s.id { current = nil }
        context.delete(s)
        try? context.save()
        restoreCurrent()
    }

    private func afterRemoval(of s: Sheet) {
        if current?.id == s.id, s.isTrashed { current = nil; restoreCurrent() }
    }

    // MARK: - Expiration

    func sweep() {
        let now = Date.now
        for s in fetch(#Predicate { $0.deletedAt == nil && !$0.isPinned && !$0.isArchived && $0.lifetimeSeconds > 0 }) {
            guard let exp = s.expiresAt, exp <= now else { continue }
            if waiters[s.id] != nil { continue }
            switch s.expiryAction {
            case .effacer: s.deletedAt = now
            case .archiver: s.isArchived = true
            case .fixer: s.isPinned = true
            }
        }
        let limit = now.addingTimeInterval(-86_400)
        for s in fetch(#Predicate { $0.deletedAt != nil }) where (s.deletedAt ?? now) < limit {
            context.delete(s)
        }
        try? context.save()
        if let c = current, c.isTrashed { current = nil; restoreCurrent() }
    }

    // MARK: - Actions

    func copyAndClose() {
        guard let s = current else { return }
        let text = editor.selectedText ?? s.text
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        haptic(.levelChange)
        if s.filePath != nil { finishFile(s, aborted: false) } else { DrawerController.shared.hide() }
    }

    func escape() {
        if showPalette { showPalette = false; return }
        DrawerController.shared.hide()
    }

    func showToast(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { toast = nil }
        }
    }

    func haptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    // MARK: - Fichiers liés (pad open / pad -w)

    func openFile(_ path: String) -> Result<Sheet, Error> {
        let url = URL(fileURLWithPath: path)
        var text = ""
        if FileManager.default.fileExists(atPath: path) {
            do { text = try String(contentsOf: url, encoding: .utf8) } catch { return .failure(error) }
        }
        let existing = fetch(#Predicate { $0.filePath == path && $0.deletedAt == nil }, limit: 1).first
        let s = existing ?? newSheet(text: text, filePath: path, select: false)
        if existing != nil { s.text = text; s.touch() }
        s.lifetime = .illimitee
        setCurrent(s)
        return .success(s)
    }

    func saveFile(_ s: Sheet) {
        guard let path = s.filePath else { return }
        do {
            try s.text.write(toFile: path, atomically: true, encoding: .utf8)
            showToast("Enregistré : \((path as NSString).lastPathComponent)")
        } catch {
            showToast("Échec de l'enregistrement : \(error.localizedDescription)")
        }
    }

    func waitForFile(_ s: Sheet) async -> Bool {
        await withCheckedContinuation { waiters[s.id] = $0 }
    }

    func isWaiting(_ s: Sheet) -> Bool { waiters[s.id] != nil }

    func finishFile(_ s: Sheet, aborted: Bool) {
        if !aborted { saveFile(s) }
        if let w = waiters.removeValue(forKey: s.id) { w.resume(returning: aborted) }
        DrawerController.shared.hide()
    }

    // MARK: - Création depuis un glisser-déposer

    @discardableResult
    func importDropped(urls: [URL], strings: [String]) -> Int {
        var created: Sheet?
        var n = 0
        for u in urls {
            guard let text = try? String(contentsOf: u, encoding: .utf8) else { continue }
            created = newSheet(text: text, select: false); n += 1
        }
        for s in strings where !s.isEmpty { created = newSheet(text: s, select: false); n += 1 }
        if let created { setCurrent(created); DrawerController.shared.show() }
        return n
    }
}
