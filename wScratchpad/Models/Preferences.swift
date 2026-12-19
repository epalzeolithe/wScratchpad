import SwiftUI
import Carbon.HIToolbox

/// Clés UserDefaults et valeurs par défaut.
enum Pref {
    static let hotKeyCode = "hotKeyCode"
    static let hotKeyMods = "hotKeyMods"
    static let edge = "edge"
    static let defaultLifetime = "defaultLifetime"
    static let defaultAction = "defaultAction"
    static let theme = "syntaxTheme"
    static let appearance = "appearance"
    static let fontName = "fontName"
    static let fontSize = "fontSize"
    static let wrap = "wrapLines"
    static let hideOnResign = "hideOnResign"
    static let showSidebar = "showSidebar"
    static let customScripts = "customScripts"
    static let lastSheetID = "lastSheetID"
    static let seeded = "seeded"

    static func register() {
        UserDefaults.standard.register(defaults: [
            hotKeyCode: kVK_Space,
            hotKeyMods: optionKey,
            edge: ScreenEdge.right.rawValue,
            defaultLifetime: Lifetime.uneHeure.rawValue,
            defaultAction: ExpiryAction.effacer.rawValue,
            theme: SyntaxTheme.carbone.rawValue,
            appearance: AppearanceMode.system.rawValue,
            fontName: "SF Mono",
            fontSize: 14.0,
            wrap: true,
            hideOnResign: false,
            showSidebar: false,
            customScripts: "[]",
        ])
    }
}

enum ScreenEdge: String, CaseIterable, Identifiable {
    case left, right, top, bottom
    var id: String { rawValue }
    var label: String {
        switch self {
        case .left: "Gauche"
        case .right: "Droite"
        case .top: "Haut"
        case .bottom: "Bas"
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "Automatique"
        case .light: "Clair"
        case .dark: "Sombre"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// Script de transformation défini par l'utilisateur : le texte passe sur l'entrée standard.
struct CustomScript: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var command: String

    static func load() -> [CustomScript] {
        let raw = UserDefaults.standard.string(forKey: Pref.customScripts) ?? "[]"
        return (try? JSONDecoder().decode([CustomScript].self, from: Data(raw.utf8))) ?? []
    }
    static func save(_ scripts: [CustomScript]) {
        if let data = try? JSONEncoder().encode(scripts), let s = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: Pref.customScripts)
        }
    }
}

enum BuildInfo {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0" }
    static var date: Date? {
        guard let s = Bundle.main.object(forInfoDictionaryKey: "ScratchpadBuildDate") as? String else { return nil }
        return ISO8601DateFormatter().date(from: s)
    }
    static var label: String { "v\(version) · build \(build)" }
}
