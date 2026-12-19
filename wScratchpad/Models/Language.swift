import SwiftUI

/// Langage détecté automatiquement ; sa couleur borde la feuille.
enum Language: String, CaseIterable {
    case texte, json, swift, python, javascript, shell, html, markdown, yaml, sql, diff

    var label: String {
        switch self {
        case .texte: "Texte"
        case .json: "JSON"
        case .swift: "Swift"
        case .python: "Python"
        case .javascript: "JavaScript"
        case .shell: "Shell"
        case .html: "HTML/XML"
        case .markdown: "Markdown"
        case .yaml: "YAML"
        case .sql: "SQL"
        case .diff: "Diff"
        }
    }

    var color: Color {
        switch self {
        case .texte: Color(red: 0.55, green: 0.57, blue: 0.62)
        case .json: Color(red: 0.95, green: 0.65, blue: 0.15)
        case .swift: Color(red: 0.98, green: 0.35, blue: 0.22)
        case .python: Color(red: 0.25, green: 0.55, blue: 0.85)
        case .javascript: Color(red: 0.93, green: 0.82, blue: 0.20)
        case .shell: Color(red: 0.30, green: 0.75, blue: 0.45)
        case .html: Color(red: 0.90, green: 0.40, blue: 0.25)
        case .markdown: Color(red: 0.55, green: 0.45, blue: 0.85)
        case .yaml: Color(red: 0.25, green: 0.75, blue: 0.75)
        case .sql: Color(red: 0.85, green: 0.45, blue: 0.70)
        case .diff: Color(red: 0.60, green: 0.75, blue: 0.30)
        }
    }

    var fileExtension: String {
        switch self {
        case .texte: "txt"
        case .json: "json"
        case .swift: "swift"
        case .python: "py"
        case .javascript: "js"
        case .shell: "sh"
        case .html: "html"
        case .markdown: "md"
        case .yaml: "yml"
        case .sql: "sql"
        case .diff: "diff"
        }
    }

    var keywords: Set<String> {
        switch self {
        case .swift: ["func", "let", "var", "if", "else", "guard", "return", "struct", "class", "enum", "extension", "protocol", "import", "for", "in", "while", "switch", "case", "default", "try", "catch", "throw", "async", "await", "self", "nil", "true", "false", "private", "public", "static", "init", "some", "any", "final"]
        case .python: ["def", "class", "import", "from", "if", "elif", "else", "for", "while", "return", "try", "except", "finally", "with", "as", "lambda", "None", "True", "False", "pass", "raise", "yield", "in", "not", "and", "or", "is", "async", "await"]
        case .javascript: ["function", "const", "let", "var", "if", "else", "return", "for", "while", "switch", "case", "break", "class", "new", "import", "export", "from", "async", "await", "try", "catch", "throw", "null", "undefined", "true", "false", "this", "typeof"]
        case .shell: ["if", "then", "else", "elif", "fi", "for", "do", "done", "while", "case", "esac", "function", "export", "echo", "cd", "sudo", "return", "in"]
        case .sql: ["select", "from", "where", "insert", "into", "values", "update", "set", "delete", "create", "table", "join", "left", "right", "inner", "on", "group", "by", "order", "limit", "and", "or", "not", "null", "as", "distinct", "having", "SELECT", "FROM", "WHERE", "INSERT", "INTO", "VALUES", "UPDATE", "SET", "DELETE", "CREATE", "TABLE", "JOIN", "LEFT", "RIGHT", "INNER", "ON", "GROUP", "BY", "ORDER", "LIMIT", "AND", "OR", "NOT", "NULL", "AS", "DISTINCT", "HAVING"]
        case .json, .yaml: ["true", "false", "null"]
        default: []
        }
    }

    /// Détection heuristique rapide (sur les premiers caractères).
    static func detect(_ text: String) -> Language {
        let sample = String(text.prefix(3000))
        let trimmed = sample.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .texte }
        let lines = trimmed.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)

        if lines.first?.hasPrefix("#!") == true {
            let l = lines[0]
            if l.contains("python") { return .python }
            if l.contains("node") { return .javascript }
            return .shell
        }
        if trimmed.hasPrefix("diff --git") || trimmed.hasPrefix("--- ") && lines.dropFirst().first?.hasPrefix("+++ ") == true
            || lines.contains(where: { $0.hasPrefix("@@ ") }) { return .diff }
        if let f = trimmed.first, f == "{" || f == "[" {
            if trimmed.count < 3000, (try? JSONSerialization.jsonObject(with: Data(trimmed.utf8))) != nil { return .json }
            if trimmed.contains("\":") || trimmed.contains("\" :") { return .json }
        }
        if trimmed.hasPrefix("<") && trimmed.contains(">") { return .html }

        func count(_ pats: [String]) -> Int { pats.reduce(0) { $0 + (sample.contains($1) ? 1 : 0) } }
        let scores: [(Language, Int)] = [
            (.swift, count(["func ", "let ", "var ", "import Foundation", "import SwiftUI", "guard ", "struct ", "-> "])),
            (.python, count(["def ", "import ", "self.", "elif ", "print(", "None", "):\n"])),
            (.javascript, count(["const ", "=> ", "function ", "console.", "require(", "export ", "===", "let "])),
            (.shell, count(["$ ", "sudo ", "echo ", "grep ", "| ", "fi\n", "then", "export ", "#!/"])),
            (.sql, count(["SELECT ", "FROM ", "WHERE ", "INSERT INTO", "CREATE TABLE", "select ", "from "])),
            (.markdown, count(["\n# ", "\n## ", "```", "**", "\n- [", "](http"]) + (trimmed.hasPrefix("# ") ? 2 : 0)),
        ]
        if let best = scores.max(by: { $0.1 < $1.1 }), best.1 >= 2 { return best.0 }

        let yamlLines = lines.filter { $0.range(of: #"^\s*(- )?[A-Za-z_][\w.-]*:(\s|$)"#, options: .regularExpression) != nil }
        if lines.count >= 2, yamlLines.count * 10 >= lines.count * 7 { return .yaml }
        return .texte
    }
}
