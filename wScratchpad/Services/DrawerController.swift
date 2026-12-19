import SwiftUI
import AppKit

final class DrawerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func cancelOperation(_ sender: Any?) {
        MainActor.assumeIsolated { AppState.shared.escape() }
    }
}

/// Fenêtre « tiroir » : glisse depuis le bord de l'écran choisi.
@MainActor
final class DrawerController: NSObject, NSWindowDelegate {
    static let shared = DrawerController()

    private(set) var panel: DrawerPanel!
    private var generation = 0
    private var savedSize: NSSize?
    private var savedOrientation: Bool?   // true = bord vertical (gauche/droite)

    var isVisible: Bool { panel?.isVisible == true && panel.alphaValue > 0.01 }

    func prepare() {
        let p = DrawerPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 640),
                            styleMask: [.borderless, .resizable],
                            backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = true
        p.minSize = NSSize(width: 380, height: 260)
        p.delegate = self
        let hosting = NSHostingController(rootView: DrawerRootView())
        hosting.sizingOptions = []
        p.contentViewController = hosting
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = .clear
        panel = p
        panel.setFrame(NSRect(x: 0, y: 0, width: 560, height: 640), display: false)
        applyAppearance()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { DrawerController.shared.applyAppearance() }
        }
    }

    func applyAppearance() {
        let mode = AppearanceMode(rawValue: UserDefaults.standard.string(forKey: Pref.appearance) ?? "") ?? .system
        panel?.appearance = mode.nsAppearance
    }

    func toggle() {
        if isVisible && panel.isKeyWindow { hide() }
        else if isVisible { NSApp.activate(); panel.makeKeyAndOrderFront(nil); AppState.shared.editor.focus() }
        else { show() }
    }

    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    func show() {
        guard let panel else { return }
        generation += 1
        let gen = generation
        let state = AppState.shared
        state.restoreCurrent()
        let edge = ScreenEdge(rawValue: UserDefaults.standard.string(forKey: Pref.edge) ?? "") ?? .right
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
        let (final, start) = frames(edge: edge, screen: screen)

        if !panel.isVisible || panel.alphaValue < 0.01 {
            panel.setFrame(reduceMotion ? final : start, display: false)
            panel.alphaValue = 0
        }
        panel.orderFrontRegardless()
        NSApp.activate()
        panel.makeKey()
        state.editor.focus()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = reduceMotion ? 0.08 : 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(final, display: true)
            panel.animator().alphaValue = 1
        } completionHandler: {
            MainActor.assumeIsolated {
                guard gen == DrawerController.shared.generation else { return }
                AppState.shared.editor.focus()
            }
        }
        state.haptic(.alignment)
    }

    func hide() {
        guard let panel, panel.isVisible else { return }
        generation += 1
        let gen = generation
        let state = AppState.shared
        if let s = state.current, s.filePath != nil, !state.isWaiting(s) { state.saveFile(s) }
        try? state.context.save()
        let edge = ScreenEdge(rawValue: UserDefaults.standard.string(forKey: Pref.edge) ?? "") ?? .right
        let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let (_, offscreen) = frames(edge: edge, screen: screen, keepCurrentSize: true)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = reduceMotion ? 0.08 : 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            if !reduceMotion { panel.animator().setFrame(offscreen, display: true) }
            panel.animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated {
                guard gen == DrawerController.shared.generation else { return }
                DrawerController.shared.panel.orderOut(nil)
                NSApp.deactivate()
            }
        }
    }

    /// Cadre final et cadre de départ (hors écran) pour un bord donné.
    private func frames(edge: ScreenEdge, screen: NSScreen, keepCurrentSize: Bool = false) -> (NSRect, NSRect) {
        let vf = screen.visibleFrame
        let m: CGFloat = 10
        let vertical = (edge == .left || edge == .right)
        var size: NSSize
        if keepCurrentSize || (savedSize != nil && savedOrientation == vertical) {
            size = keepCurrentSize ? panel.frame.size : savedSize!
        } else {
            size = vertical ? NSSize(width: min(560, vf.width * 0.45), height: vf.height * 0.82)
                            : NSSize(width: min(860, vf.width - 2 * m), height: min(420, vf.height * 0.5))
        }
        size.width = min(size.width, vf.width - 2 * m); size.height = min(size.height, vf.height - 2 * m)
        var f = NSRect(origin: .zero, size: size)
        var off = f
        switch edge {
        case .right:
            f.origin = NSPoint(x: vf.maxX - size.width - m, y: vf.midY - size.height / 2)
            off = f; off.origin.x = vf.maxX + 20
        case .left:
            f.origin = NSPoint(x: vf.minX + m, y: vf.midY - size.height / 2)
            off = f; off.origin.x = vf.minX - size.width - 20
        case .top:
            f.origin = NSPoint(x: vf.midX - size.width / 2, y: vf.maxY - size.height - m)
            off = f; off.origin.y = vf.maxY + 20
        case .bottom:
            f.origin = NSPoint(x: vf.midX - size.width / 2, y: vf.minY + m)
            off = f; off.origin.y = vf.minY - size.height - 20
        }
        return (f, off)
    }

    // MARK: NSWindowDelegate

    func windowDidEndLiveResize(_ notification: Notification) {
        savedSize = panel.frame.size
        let edge = ScreenEdge(rawValue: UserDefaults.standard.string(forKey: Pref.edge) ?? "") ?? .right
        savedOrientation = (edge == .left || edge == .right)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard UserDefaults.standard.bool(forKey: Pref.hideOnResign), isVisible else { return }
        // ne pas se masquer si une fenêtre de l'app (réglages, panneau d'enregistrement) prend le focus
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if NSApp.keyWindow == nil || NSApp.keyWindow === self.panel { if !NSApp.isActive { self.hide() } }
            }
        }
    }
}
