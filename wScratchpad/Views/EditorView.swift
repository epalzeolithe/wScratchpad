import SwiftUI
import AppKit

/// Pont entre SwiftUI et le NSTextView de l'éditeur (sélection, focus, remplacement avec annulation).
@MainActor
final class EditorProxy {
    weak var textView: NSTextView?

    var selectedText: String? {
        guard let tv = textView, tv.selectedRange().length > 0 else { return nil }
        return (tv.string as NSString).substring(with: tv.selectedRange())
    }

    func focus() {
        guard let tv = textView else { return }
        tv.window?.makeFirstResponder(tv)
    }

    /// Remplace la sélection (ou tout le texte si `wholeText`) en conservant l'historique d'annulation.
    func replace(_ newText: String, wholeText: Bool) {
        guard let tv = textView else { return }
        let range = wholeText ? NSRange(location: 0, length: (tv.string as NSString).length) : tv.selectedRange()
        if tv.shouldChangeText(in: range, replacementString: newText) {
            tv.textStorage?.replaceCharacters(in: range, with: newText)
            tv.didChangeText()
            tv.setSelectedRange(NSRange(location: range.location, length: (newText as NSString).length))
        }
    }

    func find() { textView?.performFindPanelAction(NSMenuItem(title: "", action: nil, keyEquivalent: "").withTag(Int(NSFindPanelAction.showFindPanel.rawValue))) }
}

private extension NSMenuItem {
    func withTag(_ t: Int) -> NSMenuItem { tag = t; return self }
}

struct EditorView: NSViewRepresentable {
    @Binding var text: String
    var sheetID: UUID
    var language: Language
    var theme: SyntaxTheme
    var fontName: String
    var fontSize: Double
    var wrap: Bool
    var proxy: EditorProxy

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    static func font(name: String, size: Double) -> NSFont {
        if name == "SF Mono" || name.isEmpty { return .monospacedSystemFont(ofSize: size, weight: .regular) }
        return NSFont(name: name, size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        let tv = NSTextView(frame: .zero)
        tv.isRichText = false
        tv.allowsUndo = true
        tv.usesFindBar = true
        tv.isIncrementalSearchingEnabled = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.drawsBackground = false
        tv.textContainerInset = NSSize(width: 14, height: 12)
        tv.insertionPointColor = .controlAccentColor
        tv.isVerticallyResizable = true
        tv.autoresizingMask = [.width]
        tv.delegate = context.coordinator
        tv.setAccessibilityLabel("Texte de la feuille")
        scroll.documentView = tv
        context.coordinator.textView = tv
        proxy.textView = tv
        configure(tv, scroll: scroll)
        tv.string = text
        context.coordinator.rehighlight(force: true)
        return scroll
    }

    private func configure(_ tv: NSTextView, scroll: NSScrollView) {
        if wrap {
            tv.isHorizontallyResizable = false
            tv.textContainer?.widthTracksTextView = true
            tv.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
            scroll.hasHorizontalScroller = false
        } else {
            tv.isHorizontallyResizable = true
            tv.textContainer?.widthTracksTextView = false
            tv.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            scroll.hasHorizontalScroller = true
        }
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let c = context.coordinator
        c.parent = self
        guard let tv = c.textView else { return }
        proxy.textView = tv
        var needsHighlight = false
        if c.sheetID != sheetID {
            c.sheetID = sheetID
            tv.string = text
            tv.undoManager?.removeAllActions()
            tv.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
            needsHighlight = true
        } else if tv.string != text {
            let sel = tv.selectedRange()
            tv.string = text
            let len = (text as NSString).length
            tv.setSelectedRange(NSRange(location: min(sel.location, len), length: 0))
            needsHighlight = true
        }
        if c.wrap != wrap { c.wrap = wrap; configure(tv, scroll: scroll); needsHighlight = true }
        if c.language != language || c.theme != theme || c.fontName != fontName || c.fontSize != fontSize { needsHighlight = true }
        if needsHighlight { c.rehighlight(force: true) }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: EditorView
        weak var textView: NSTextView?
        var sheetID: UUID?
        var language: Language?
        var theme: SyntaxTheme?
        var fontName = "", fontSize = 0.0
        var wrap = true

        init(_ parent: EditorView) { self.parent = parent; self.wrap = parent.wrap }

        func textDidChange(_ notification: Notification) {
            guard let tv = textView else { return }
            parent.text = tv.string
            if !tv.hasMarkedText() { rehighlight(force: false) }
        }

        func rehighlight(force: Bool) {
            guard let tv = textView, let storage = tv.textStorage else { return }
            language = parent.language; theme = parent.theme; fontName = parent.fontName; fontSize = parent.fontSize
            let font = EditorView.font(name: parent.fontName, size: parent.fontSize)
            let sel = tv.selectedRanges
            Highlighter.apply(to: storage, language: parent.language, theme: parent.theme, font: font)
            tv.typingAttributes = [.font: font, .foregroundColor: NSColor.labelColor]
            tv.selectedRanges = sel
        }
    }
}
