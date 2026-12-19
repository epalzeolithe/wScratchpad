import Foundation

enum TransformError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let m) = self { m } else { nil } }
}

struct Transform: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    let keywords: String
    var needsRegex = false
    var script: CustomScript? = nil
    let run: @Sendable (String) throws -> String

    static func == (l: Transform, r: Transform) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }

    static func lines(_ t: String) -> [String] { t.components(separatedBy: "\n") }

    static let builtin: [Transform] = [
        Transform(id: "sort-asc", name: "Trier les lignes (A → Z)", icon: "arrow.up.arrow.down", keywords: "trier sort") {
            lines($0).sorted { $0.localizedStandardCompare($1) == .orderedAscending }.joined(separator: "\n")
        },
        Transform(id: "sort-desc", name: "Trier les lignes (Z → A)", icon: "arrow.up.arrow.down", keywords: "trier sort inverse") {
            lines($0).sorted { $0.localizedStandardCompare($1) == .orderedDescending }.joined(separator: "\n")
        },
        Transform(id: "reverse", name: "Inverser l'ordre des lignes", icon: "arrow.uturn.up", keywords: "reverse inverser") {
            lines($0).reversed().joined(separator: "\n")
        },
        Transform(id: "dedupe", name: "Dédoublonner les lignes", icon: "rectangle.stack.badge.minus", keywords: "unique dedupe doublons") {
            var seen = Set<String>()
            return lines($0).filter { seen.insert($0).inserted }.joined(separator: "\n")
        },
        Transform(id: "trim", name: "Supprimer les espaces en bout de ligne", icon: "scissors", keywords: "trim espaces") {
            lines($0).map { $0.replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression) }.joined(separator: "\n")
        },
        Transform(id: "no-empty", name: "Supprimer les lignes vides", icon: "line.3.horizontal.decrease", keywords: "vides empty") {
            lines($0).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: "\n")
        },
        Transform(id: "json-pretty", name: "JSON joli", icon: "curlybraces", keywords: "json pretty indent") { try jsonFormat($0, pretty: true) },
        Transform(id: "json-min", name: "JSON minifié", icon: "curlybraces.square", keywords: "json minify compact") { try jsonFormat($0, pretty: false) },
        Transform(id: "b64-enc", name: "Encoder en base64", icon: "lock", keywords: "base64 encode") { Data($0.utf8).base64EncodedString() },
        Transform(id: "b64-dec", name: "Décoder le base64", icon: "lock.open", keywords: "base64 decode") {
            let s = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let d = Data(base64Encoded: s, options: .ignoreUnknownCharacters), let r = String(data: d, encoding: .utf8) else {
                throw TransformError.message("Base64 invalide")
            }
            return r
        },
        Transform(id: "url-enc", name: "Encoder en URL (%XX)", icon: "link", keywords: "url encode percent") {
            $0.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? $0
        },
        Transform(id: "url-dec", name: "Décoder l'URL", icon: "link.badge.plus", keywords: "url decode percent") {
            $0.removingPercentEncoding ?? $0
        },
        Transform(id: "upper", name: "MAJUSCULES", icon: "textformat.size.larger", keywords: "casse upper") { $0.uppercased() },
        Transform(id: "lower", name: "minuscules", icon: "textformat.size.smaller", keywords: "casse lower") { $0.lowercased() },
        Transform(id: "title", name: "Première Lettre En Capitale", icon: "textformat", keywords: "casse title capitalize") { $0.capitalized },
        Transform(id: "camel", name: "camelCase", icon: "textformat.abc", keywords: "casse camel") { words($0).enumerated().map { $0.offset == 0 ? $0.element.lowercased() : $0.element.capitalized }.joined() },
        Transform(id: "snake", name: "snake_case", icon: "textformat.abc.dottedunderline", keywords: "casse snake") { words($0).map { $0.lowercased() }.joined(separator: "_") },
        Transform(id: "kebab", name: "kebab-case", icon: "minus", keywords: "casse kebab") { words($0).map { $0.lowercased() }.joined(separator: "-") },
        Transform(id: "regex", name: "Rechercher-remplacer (regex)…", icon: "magnifyingglass", keywords: "regex remplacer replace chercher", needsRegex: true) { $0 },
    ]

    static func words(_ s: String) -> [String] {
        // sépare sur non-alphanumériques et sur les frontières camelCase
        let spaced = s.replacingOccurrences(of: #"([a-z0-9])([A-Z])"#, with: "$1 $2", options: .regularExpression)
        return spaced.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    static func jsonFormat(_ s: String, pretty: Bool) throws -> String {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(s.utf8), options: [.fragmentsAllowed]) else {
            throw TransformError.message("JSON invalide")
        }
        var opts: JSONSerialization.WritingOptions = [.fragmentsAllowed, .withoutEscapingSlashes]
        if pretty { opts.formUnion([.prettyPrinted, .sortedKeys]) }
        guard let d = try? JSONSerialization.data(withJSONObject: obj, options: opts), let r = String(data: d, encoding: .utf8) else {
            throw TransformError.message("JSON invalide")
        }
        return r
    }

    static func regexReplace(_ text: String, pattern: String, replacement: String) throws -> String {
        guard !pattern.isEmpty else { return text }
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else {
            throw TransformError.message("Expression régulière invalide")
        }
        return re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: replacement)
    }

    static func all(scripts: [CustomScript]) -> [Transform] {
        builtin + scripts.map {
            Transform(id: "script-\($0.id)", name: $0.name, icon: "terminal", keywords: "script \($0.command)", script: $0) { $0 }
        }
    }
}
