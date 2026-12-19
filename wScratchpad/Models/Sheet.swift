import Foundation
import SwiftData

/// Durée de vie d'une feuille éphémère.
enum Lifetime: Double, CaseIterable, Identifiable {
    case quinzeMinutes = 900
    case uneHeure = 3600
    case sixHeures = 21600
    case unJour = 86400
    case septJours = 604800
    case illimitee = 0

    var id: Double { rawValue }
    var label: String {
        switch self {
        case .quinzeMinutes: "15 minutes"
        case .uneHeure: "1 heure"
        case .sixHeures: "6 heures"
        case .unJour: "24 heures"
        case .septJours: "7 jours"
        case .illimitee: "Illimitée"
        }
    }
}

/// Ce qui arrive à une feuille quand sa durée de vie est écoulée.
enum ExpiryAction: String, CaseIterable, Identifiable {
    case effacer, archiver, fixer
    var id: String { rawValue }
    var label: String {
        switch self {
        case .effacer: "S'efface (corbeille 24 h)"
        case .archiver: "S'archive"
        case .fixer: "Se fixe"
        }
    }
    var icon: String {
        switch self {
        case .effacer: "trash"
        case .archiver: "archivebox"
        case .fixer: "pin"
        }
    }
}

@Model
final class Sheet {
    @Attribute(.unique) var id: UUID
    var text: String
    var createdAt: Date
    var updatedAt: Date
    var lifetimeSeconds: Double
    var expiryActionRaw: String
    var isPinned: Bool
    var isArchived: Bool
    var deletedAt: Date?
    var languageRaw: String
    var pipeCommand: String
    var pipeEnabled: Bool
    var filePath: String?

    init(text: String = "", lifetime: Lifetime = .uneHeure, action: ExpiryAction = .effacer, filePath: String? = nil) {
        self.id = UUID()
        self.text = text
        self.createdAt = .now
        self.updatedAt = .now
        self.lifetimeSeconds = lifetime.rawValue
        self.expiryActionRaw = action.rawValue
        self.isPinned = false
        self.isArchived = false
        self.deletedAt = nil
        self.languageRaw = Language.detect(text).rawValue
        self.pipeCommand = "jq ."
        self.pipeEnabled = false
        self.filePath = filePath
    }

    var language: Language { Language(rawValue: languageRaw) ?? .texte }
    var expiryAction: ExpiryAction {
        get { ExpiryAction(rawValue: expiryActionRaw) ?? .effacer }
        set { expiryActionRaw = newValue.rawValue }
    }
    var lifetime: Lifetime {
        get { Lifetime(rawValue: lifetimeSeconds) ?? .uneHeure }
        set { lifetimeSeconds = newValue.rawValue }
    }
    var isTrashed: Bool { deletedAt != nil }

    /// Date d'expiration, nil si la feuille ne s'efface pas.
    var expiresAt: Date? {
        guard !isPinned, !isArchived, !isTrashed, lifetimeSeconds > 0 else { return nil }
        return updatedAt.addingTimeInterval(lifetimeSeconds)
    }

    var title: String {
        if let filePath { return (filePath as NSString).lastPathComponent }
        let first = text.split(whereSeparator: \.isNewline).first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        guard let first else { return "Feuille vierge" }
        return String(first.trimmingCharacters(in: .whitespaces).prefix(80))
    }

    /// Aperçu de deux lignes (hors titre).
    var preview: String {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let rest = filePath == nil ? Array(lines.dropFirst()) : lines
        return rest.prefix(2).joined(separator: "\n")
    }

    func touch() { updatedAt = .now }
}

enum SheetStore {
    static let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("wScratchpad", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let container: ModelContainer = {
        let config = ModelConfiguration(url: directory.appendingPathComponent("Scratchpad.store"))
        do {
            return try ModelContainer(for: Sheet.self, configurations: config)
        } catch {
            // Base illisible : repartir à zéro plutôt que de planter.
            try? FileManager.default.removeItem(at: directory.appendingPathComponent("Scratchpad.store"))
            return try! ModelContainer(for: Sheet.self, configurations: config)
        }
    }()

    @MainActor static var context: ModelContext { container.mainContext }
}
