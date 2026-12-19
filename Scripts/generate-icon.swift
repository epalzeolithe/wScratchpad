#!/usr/bin/env swift
// Génère l'icône de wScratchpad dans Assets.xcassets/AppIcon.appiconset.
// Usage : swift Scripts/generate-icon.swift
// Motif : une feuille volante de papier carbone qui sort d'un tiroir sombre, avec un curseur orange.
import AppKit
import CoreGraphics

let outDir = URL(fileURLWithPath: "wScratchpad/Assets.xcassets/AppIcon.appiconset")

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func render(size: Int) -> Data {
    let s = CGFloat(size)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setLineCap(.round); ctx.setLineJoin(.round)
    let bg = CGGradient(colorsSpace: space, colors: [rgb(0x24304A), rgb(0x0B1020)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: s / 2, y: s), end: CGPoint(x: s / 2, y: 0), options: [])
    // Feuille
    let sheet = CGRect(x: s * 0.22, y: s * 0.18, width: s * 0.56, height: s * 0.66)
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.04, color: rgb(0x000000, 0.5))
    ctx.setFillColor(rgb(0xF3EEE2))
    ctx.addPath(CGPath(roundedRect: sheet, cornerWidth: s * 0.05, cornerHeight: s * 0.05, transform: nil))
    ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    // Liseré
    ctx.setStrokeColor(rgb(0xE85433)); ctx.setLineWidth(s * 0.012)
    ctx.addPath(CGPath(roundedRect: sheet.insetBy(dx: s * 0.012, dy: s * 0.012), cornerWidth: s * 0.04, cornerHeight: s * 0.04, transform: nil))
    ctx.strokePath()
    // Lignes de texte
    ctx.setStrokeColor(rgb(0x24304A, 0.85)); ctx.setLineWidth(s * 0.028)
    for (i, w) in [0.34, 0.26, 0.38, 0.18].enumerated() {
        let y = s * (0.72 - CGFloat(i) * 0.1)
        ctx.move(to: CGPoint(x: s * 0.30, y: y)); ctx.addLine(to: CGPoint(x: s * (0.30 + w), y: y))
        ctx.strokePath()
    }
    // Curseur
    ctx.setFillColor(rgb(0xE85433))
    ctx.fill(CGRect(x: s * 0.50, y: s * 0.27, width: s * 0.035, height: s * 0.1))
    // Fente du tiroir
    ctx.setFillColor(rgb(0x070A14))
    ctx.addPath(CGPath(roundedRect: CGRect(x: s * 0.12, y: s * 0.08, width: s * 0.76, height: s * 0.16), cornerWidth: s * 0.04, cornerHeight: s * 0.04, transform: nil))
    ctx.fillPath()
    ctx.setStrokeColor(rgb(0xE85433)); ctx.setLineWidth(s * 0.014)
    ctx.move(to: CGPoint(x: s * 0.42, y: s * 0.16)); ctx.addLine(to: CGPoint(x: s * 0.58, y: s * 0.16))
    ctx.strokePath()
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}
for size in [16, 32, 64, 128, 256, 512, 1024] {
    try render(size: size).write(to: outDir.appendingPathComponent("icon_\(size).png"))
}
print("Icônes générées dans \(outDir.path)")
