// The emoji a word names, in a small bar under the word while it is typed
// (../apple/Core/Emoji.swift, as on the iOS keyboard's strip). Off unless
// turned on in the Diafon menu. The bar changes nothing by itself: the down
// or the right arrow steps into it, the left and right arrows move, Return
// or the space puts the emoji in place of the word; a click does the same.
// The up arrow or Esc puts it away for the word, where it stands over the
// app's own list. Non-activating: focus stays in the app.
import Cocoa

final class EmojiBar {
    static let shared = EmojiBar()
    static let most = 6

    private(set) var list: [String] = []
    /// The emoji the arrows stand on; nil until the down arrow steps in.
    private(set) var at: Int? { didSet { view?.at = at } }
    /// Whose word the bar shows, and what a click does.
    private(set) weak var owner: AnyObject?
    private var onPick: ((String) -> Void)?
    private var panel: NSPanel?
    private var view: Cells?

    static var on: Bool {
        get { UserDefaults.standard.bool(forKey: "emoji") }
        set { UserDefaults.standard.set(newValue, forKey: "emoji") }
    }

    func shows(for owner: AnyObject) -> Bool { self.owner === owner && !list.isEmpty && panel?.isVisible == true }
    var active: Bool { at != nil }

    /// Show `emoji` under `rect` (the word's place on the screen, or nil: the bottom middle).
    func show(_ emoji: [String], under rect: NSRect?, owner: AnyObject, pick: @escaping (String) -> Void) {
        let emoji = Array(emoji.prefix(Self.most))
        guard !emoji.isEmpty else { hide(); return }
        if panel == nil { build() }
        guard let panel, let view else { return }
        if emoji != list { at = nil }
        list = emoji; self.owner = owner; onPick = pick
        view.list = emoji; view.at = at
        let size = Cells.size(emoji.count)
        var origin: NSPoint
        if let r = rect, let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(r.origin) }) {
            origin = NSPoint(x: r.minX - Cells.pad, y: r.minY - size.height - 6)
            origin.x = min(max(origin.x, screen.visibleFrame.minX + 8), screen.visibleFrame.maxX - size.width - 8)
            if origin.y < screen.visibleFrame.minY { origin.y = r.maxY + 6 }
        } else if let screen = NSScreen.main {
            origin = NSPoint(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.minY + 90)
        } else { return }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        list = []; at = nil; owner = nil; onPick = nil
        panel?.orderOut(nil)
    }

    func stepIn() { if !list.isEmpty { at = 0 } }
    func stepOut() { at = nil }
    func move(_ by: Int) {
        guard let i = at, !list.isEmpty else { return }
        at = (i + by + list.count) % list.count
    }
    var chosen: String? { at.flatMap { list.indices.contains($0) ? list[$0] : nil } }

    private func build() {
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: Cells.size(1)),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .popUpMenu
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.becomesKeyOnlyIfNeeded = true
        p.collectionBehavior = [.canJoinAllSpaces, .transient]
        let bg = NSVisualEffectView(frame: p.contentView!.bounds)
        bg.autoresizingMask = [.width, .height]
        bg.material = .popover
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 9
        bg.layer?.masksToBounds = true
        p.contentView = bg
        let v = Cells(frame: bg.bounds)
        v.autoresizingMask = [.width, .height]
        v.onClick = { [weak self] i in
            guard let self, self.list.indices.contains(i) else { return }
            self.onPick?(self.list[i])
        }
        bg.addSubview(v)
        panel = p; view = v
    }

    /// The emoji side by side, the chosen one on a tinted ground.
    private final class Cells: NSView {
        static let cell: CGFloat = 36, pad: CGFloat = 6, height: CGFloat = 40
        static func size(_ n: Int) -> NSSize { NSSize(width: cell * CGFloat(n) + pad * 2, height: height) }
        var list: [String] = [] { didSet { needsDisplay = true } }
        var at: Int? { didSet { needsDisplay = true } }
        var onClick: ((Int) -> Void)?

        private func rect(_ i: Int) -> NSRect { NSRect(x: Self.pad + Self.cell * CGFloat(i), y: 4, width: Self.cell, height: Self.height - 8) }

        override func draw(_ dirty: NSRect) {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 21)]
            for (i, e) in list.enumerated() {
                let r = rect(i)
                if at == i {
                    NSColor.controlAccentColor.withAlphaComponent(0.28).setFill()
                    NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 0), xRadius: 6, yRadius: 6).fill()
                }
                let s = (e as NSString).size(withAttributes: attrs)
                (e as NSString).draw(at: NSPoint(x: r.midX - s.width / 2, y: r.midY - s.height / 2), withAttributes: attrs)
            }
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            let p = convert(event.locationInWindow, from: nil)
            if let i = list.indices.first(where: { rect($0).insetBy(dx: 0, dy: -4).contains(p) }) { onClick?(i) }
        }
    }
}
