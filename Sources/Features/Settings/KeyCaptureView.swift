import AppKit

/// Campo que captura uma tecla com modificadores opcionais (acorde). Usado no remapeamento.
/// Aceita tecla simples (J) ou acorde (⌘C).
final class KeyCaptureView: NSView {
    var onCapture: ((KeyCombo) -> Void)?

    var combo: KeyCombo? {
        didSet { needsDisplay = true }
    }
    var placeholder = "Clique e tecle"

    private var recording = false { didSet { needsDisplay = true } }
    private var monitor: Any?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) não implementado") }

    override var intrinsicContentSize: NSSize { NSSize(width: 110, height: 26) }

    override func mouseDown(with event: NSEvent) {
        recording ? stop() : start()
    }

    private func start() {
        recording = true
        HotkeyGate.suspended = true
        window?.makeFirstResponder(self)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] ev in
            guard let self else { return ev }
            let mods = ev.modifierFlags.intersection([.command, .option, .control, .shift])
            // Esc sem modificador cancela; Esc COM modificador é capturável.
            if ev.keyCode == 53, mods.isEmpty { self.stop(); return nil }
            let captured = KeyCombo(keyCode: ev.keyCode, modifiers: mods.rawValue)
            self.combo = captured
            self.onCapture?(captured)
            self.stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        HotkeyGate.suspended = false
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
        (recording ? NSColor.controlAccentColor.withAlphaComponent(0.15)
                   : NSColor.textBackgroundColor).setFill()
        path.fill()
        (recording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        path.lineWidth = recording ? 2 : 1
        path.stroke()

        let text: String
        let color: NSColor
        if recording {
            text = "tecle…"
            color = .secondaryLabelColor
        } else if let combo {
            text = combo.displayString
            color = .labelColor
        } else {
            text = placeholder
            color = .secondaryLabelColor
        }

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: color,
            .paragraphStyle: style,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(in: NSRect(x: 2, y: (bounds.height - size.height) / 2,
                                           width: bounds.width - 4, height: size.height),
                                withAttributes: attrs)
    }
}
