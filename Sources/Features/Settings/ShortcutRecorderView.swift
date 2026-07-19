import AppKit

/// Campo que grava uma combinação de teclas. Clique para gravar; tecle o atalho.
/// Enquanto grava, suspende os atalhos globais (HotkeyGate) para não dispará-los.
final class ShortcutRecorderView: NSView {
    var onChange: ((KeyCombo) -> Void)?

    var combo: KeyCombo? {
        didSet { needsDisplay = true }
    }

    private var recording = false {
        didSet { needsDisplay = true }
    }
    private var monitor: Any?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) não implementado") }

    override var intrinsicContentSize: NSSize { NSSize(width: 150, height: 28) }
    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        recording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        recording = true
        HotkeyGate.suspended = true
        window?.makeFirstResponder(self)

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] ev in
            guard let self else { return ev }

            if ev.keyCode == 53 {          // Esc cancela a gravação
                self.stopRecording()
                return nil
            }

            let mods = ev.modifierFlags.intersection([.command, .option, .control, .shift])
            guard !mods.isEmpty else {     // exige ao menos um modificador
                NSSound.beep()
                return nil
            }

            let newCombo = KeyCombo(keyCode: ev.keyCode, modifiers: mods.rawValue)
            self.combo = newCombo
            self.onChange?(newCombo)
            self.stopRecording()
            return nil                     // consome o evento
        }
    }

    private func stopRecording() {
        recording = false
        HotkeyGate.suspended = false
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        (recording ? NSColor.controlAccentColor.withAlphaComponent(0.15)
                   : NSColor.textBackgroundColor).setFill()
        bg.fill()
        (recording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        bg.lineWidth = recording ? 2 : 1
        bg.stroke()

        let text: String
        let color: NSColor
        if recording {
            text = "Tecle o atalho…  (Esc cancela)"
            color = .secondaryLabelColor
        } else if let combo {
            text = combo.displayString
            color = .labelColor
        } else {
            text = "Clique para gravar"
            color = .secondaryLabelColor
        }

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: recording ? 11 : 13, weight: .medium),
            .foregroundColor: color,
            .paragraphStyle: style,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let rect = NSRect(x: 4, y: (bounds.height - size.height) / 2,
                          width: bounds.width - 8, height: size.height)
        (text as NSString).draw(in: rect, withAttributes: attrs)
    }
}
