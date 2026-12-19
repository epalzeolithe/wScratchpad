import AppKit
import SwiftUI

/// Thèmes de coloration : chaque couleur a une variante claire et une variante sombre.
enum SyntaxTheme: String, CaseIterable, Identifiable {
    case carbone, poste, encre
    var id: String { rawValue }
    var label: String {
        switch self {
        case .carbone: "Carbone"
        case .poste: "Bureau de poste"
        case .encre: "Encre"
        }
    }

    private func dyn(_ light: UInt32, _ dark: UInt32) -> NSColor {
        func c(_ h: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255, blue: CGFloat(h & 0xFF) / 255, alpha: 1)
        }
        return NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? c(dark) : c(light) }
    }

    var keyword: NSColor {
        switch self {
        case .carbone: dyn(0xB0306A, 0xFF7AB2)
        case .poste: dyn(0xA33B1F, 0xF0875F)
        case .encre: dyn(0x1D3C8F, 0x8FB0FF)
        }
    }
    var string: NSColor {
        switch self {
        case .carbone: dyn(0xC4331F, 0xFF8170)
        case .poste: dyn(0x2E6B3A, 0x8CD39A)
        case .encre: dyn(0x0F6F5C, 0x6FE0C5)
        }
    }
    var number: NSColor {
        switch self {
        case .carbone: dyn(0x1C46C2, 0x9A8CFF)
        case .poste: dyn(0x8A5A00, 0xE9B955)
        case .encre: dyn(0x7A2F9C, 0xD7A3F5)
        }
    }
    var comment: NSColor { dyn(0x7B8190, 0x7F869A) }
    var type: NSColor {
        switch self {
        case .carbone: dyn(0x0E6E87, 0x6BDFFF)
        case .poste: dyn(0x6B4A8C, 0xC3A5E8)
        case .encre: dyn(0x8C4A12, 0xF2A768)
        }
    }
    var key: NSColor {
        switch self {
        case .carbone: dyn(0x3B5BA5, 0x7DB6FF)
        case .poste: dyn(0x1F5F7A, 0x7CC8E4)
        case .encre: dyn(0x93345D, 0xFF9DBE)
        }
    }
    var added: NSColor { dyn(0x1C7A2E, 0x7BE08E) }
    var removed: NSColor { dyn(0xB3261E, 0xFF8A80) }
    var plain: NSColor { .labelColor }
}
