import AppKit

/// Coloration syntaxique légère à base d'expressions régulières.
enum Highlighter {
    private enum Kind { case keyword, string, number, comment, type, key, added, removed }
    private struct Rule { let regex: NSRegularExpression; let kind: Kind }

    private static var cache: [Language: [Rule]] = [:]

    private static func rx(_ p: String, _ kind: Kind, _ opts: NSRegularExpression.Options = [.anchorsMatchLines]) -> Rule? {
        (try? NSRegularExpression(pattern: p, options: opts)).map { Rule(regex: $0, kind: kind) }
    }

    private static func rules(for lang: Language) -> [Rule] {
        if let r = cache[lang] { return r }
        var r: [Rule?] = []
        let dq = #""(?:\\.|[^"\\\n])*""#
        let sq = #"'(?:\\.|[^'\\\n])*'"#
        let num = #"\b\d+(?:\.\d+)?\b"#
        let kw: Rule? = lang.keywords.isEmpty ? nil
            : rx(#"\b(?:"# + lang.keywords.sorted().joined(separator: "|") + #")\b"#, .keyword)
        switch lang {
        case .texte: break
        case .json:
            r = [rx(num, .number), rx(dq, .string), rx(#""(?:\\.|[^"\\\n])*"(?=\s*:)"#, .key), kw]
        case .swift, .javascript:
            r = [kw, rx(#"\b[A-Z][A-Za-z0-9_]*\b"#, .type, []), rx(num, .number), rx(dq, .string), rx(sq, .string), rx("`[^`]*`", .string),
                 rx(#"//.*$"#, .comment), rx(#"/\*[\s\S]*?\*/"#, .comment, [])]
        case .python:
            r = [kw, rx(#"\b[A-Z][A-Za-z0-9_]*\b"#, .type, []), rx(num, .number), rx(dq, .string), rx(sq, .string), rx(#"(?:^|\s)#.*$"#, .comment)]
        case .shell:
            r = [kw, rx(#"\$\{[^}]*\}|\$[A-Za-z_]\w*"#, .type), rx(#"(?<=\s)--?[A-Za-z][\w-]*"#, .key), rx(num, .number), rx(dq, .string), rx(sq, .string),
                 rx(#"(?:^|\s)#.*$"#, .comment)]
        case .sql:
            r = [kw, rx(num, .number), rx(sq, .string), rx(dq, .string), rx(#"--.*$"#, .comment)]
        case .yaml:
            r = [rx(#"^\s*(?:- )?[A-Za-z_][\w.-]*(?=:)"#, .key), kw, rx(num, .number), rx(dq, .string), rx(sq, .string), rx(#"(?:^|\s)#.*$"#, .comment)]
        case .html:
            r = [rx(#"</?[A-Za-z][\w:-]*|/?>"#, .keyword), rx(#"\b[\w:-]+(?==)"#, .key), rx(dq, .string), rx(sq, .string), rx(#"<!--[\s\S]*?-->"#, .comment, [])]
        case .markdown:
            r = [rx(#"^#{1,6} .*$"#, .keyword), rx(#"\*\*[^*\n]+\*\*"#, .type), rx("`[^`\n]+`", .string), rx("^```.*$", .comment), rx(#"^\s*(?:[-*+]|\d+\.) "#, .number),
                 rx(#"\[[^\]\n]*\]\([^)\n]*\)"#, .key)]
        case .diff:
            r = [rx(#"^\+(?!\+\+).*$"#, .added), rx(#"^-(?!--).*$"#, .removed), rx(#"^@@.*$"#, .keyword), rx(#"^(?:diff|index|\+\+\+|---) .*$"#, .comment)]
        }
        let compiled = r.compactMap { $0 }
        cache[lang] = compiled
        return compiled
    }

    static func apply(to storage: NSTextStorage, language: Language, theme: SyntaxTheme, font: NSFont) {
        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.addAttributes([.font: font, .foregroundColor: theme.plain], range: full)
        if storage.length < 250_000 {
            let s = storage.string
            for rule in rules(for: language) {
                let color: NSColor
                switch rule.kind {
                case .keyword: color = theme.keyword
                case .string: color = theme.string
                case .number: color = theme.number
                case .comment: color = theme.comment
                case .type: color = theme.type
                case .key: color = theme.key
                case .added: color = theme.added
                case .removed: color = theme.removed
                }
                rule.regex.enumerateMatches(in: s, range: full) { m, _, _ in
                    if let r = m?.range { storage.addAttribute(.foregroundColor, value: color, range: r) }
                }
            }
        }
        storage.endEditing()
    }
}
