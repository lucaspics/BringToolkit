import AppKit

/// Janelinha do ⌘⇧L: "Dormir em [ N ] minutos". Enter confirma, Esc cancela.
///
/// Diferente dos outros HUDs, esta janela PRECISA do teclado — então o app é ativado
/// enquanto ela está aberta e o app anterior volta ao foco quando ela fecha.
final class SleepTimerPromptPanel: NSPanel, NSTextFieldDelegate {
    private static let cornerRadius: CGFloat = 16
    private static let panelSize = NSSize(width: 300, height: 158)
    private static let fadeDuration: TimeInterval = 0.16

    var onConfirm: ((Int) -> Void)?

    private let effectView = NSVisualEffectView()
    private let shadowView = HUDShadowView(cornerRadius: SleepTimerPromptPanel.cornerRadius)
    private let titleLabel = NSTextField(labelWithString: "Dormir em")
    private let minutesField = NSTextField(string: "")
    private let unitLabel = NSTextField(labelWithString: "minutos")
    private let presetStack = NSStackView()
    private let startButton = NSButton(title: "Iniciar", target: nil, action: nil)
    private let cancelButton = NSButton(title: "Cancelar", target: nil, action: nil)

    /// App que estava em foco antes de abrirmos (volta a receber foco no fim).
    private var previousApp: NSRunningApplication?
    /// Ignora o resignKey do próprio instante da apresentação.
    private var acceptsResignKey = false

    init() {
        super.init(contentRect: .zero,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)

        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false           // a sombra é desenhada (ver HUDShadowView)
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        effectView.material = .hudWindow
        effectView.state = .active
        effectView.blendingMode = .behindWindow
        effectView.maskImage = Self.roundedMaskImage(radius: Self.cornerRadius)

        let container = NSView()
        container.wantsLayer = true
        container.addSubview(shadowView)
        container.addSubview(effectView)
        contentView = container

        buildContent()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // MARK: - Conteúdo

    private func buildContent() {
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = .secondaryLabelColor

        let formatter = NumberFormatter()
        formatter.allowsFloats = false
        formatter.minimum = 1
        formatter.maximum = 1440
        minutesField.formatter = formatter
        minutesField.font = .monospacedDigitSystemFont(ofSize: 22, weight: .medium)
        minutesField.alignment = .center
        minutesField.delegate = self
        minutesField.focusRingType = .none
        minutesField.translatesAutoresizingMaskIntoConstraints = false
        minutesField.widthAnchor.constraint(equalToConstant: 86).isActive = true
        minutesField.heightAnchor.constraint(equalToConstant: 34).isActive = true

        unitLabel.font = .systemFont(ofSize: 13)
        unitLabel.textColor = .secondaryLabelColor

        let inputRow = NSStackView(views: [minutesField, unitLabel])
        inputRow.orientation = .horizontal
        inputRow.alignment = .centerY
        inputRow.spacing = 8

        presetStack.orientation = .horizontal
        presetStack.spacing = 6
        for minutes in [5, 15, 30, 60] {
            let btn = NSButton(title: "\(minutes)", target: self, action: #selector(applyPreset(_:)))
            btn.bezelStyle = .rounded
            btn.controlSize = .small
            btn.tag = minutes
            presetStack.addArrangedSubview(btn)
        }

        cancelButton.bezelStyle = .rounded
        cancelButton.target = self
        cancelButton.action = #selector(cancelPressed)
        cancelButton.keyEquivalent = "\u{1b}"     // Esc

        startButton.bezelStyle = .rounded
        startButton.target = self
        startButton.action = #selector(confirm)
        startButton.keyEquivalent = "\r"          // Enter

        let buttonRow = NSStackView(views: [cancelButton, startButton])
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 8

        let stack = NSStackView(views: [titleLabel, inputRow, presetStack, buttonRow])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        effectView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: effectView.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: effectView.centerYAnchor),
        ])
    }

    // MARK: - API

    func present(minutes: Int) {
        minutesField.stringValue = "\(minutes)"
        layoutContent()

        previousApp = NSWorkspace.shared.frontmostApplication
        NSApp.activate(ignoringOtherApps: true)

        alphaValue = isVisible ? alphaValue : 0
        makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.fadeDuration
            self.animator().alphaValue = 1
        }

        // Campo focado com o valor selecionado: digitar já substitui.
        makeFirstResponder(minutesField)
        minutesField.currentEditor()?.selectAll(nil)

        acceptsResignKey = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.acceptsResignKey = true
        }
    }

    func dismiss() {
        acceptsResignKey = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = Self.fadeDuration
            self.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self else { return }
            self.orderOut(nil)
            // Devolve o foco a quem estava em uso (o app é LSUIElement, sem janelas próprias).
            self.previousApp?.activate()
            self.previousApp = nil
        })
    }

    // MARK: - Ações

    @objc private func applyPreset(_ sender: NSButton) {
        minutesField.stringValue = "\(sender.tag)"
        makeFirstResponder(minutesField)
        minutesField.currentEditor()?.selectAll(nil)
    }

    @objc private func cancelPressed() { dismiss() }

    @objc private func confirm() {
        // O campo pode estar em edição: o valor "oficial" ainda está no field editor.
        let typed = minutesField.currentEditor()?.string ?? minutesField.stringValue
        guard let minutes = Int(typed.trimmingCharacters(in: .whitespaces)),
              minutes >= 1, minutes <= 1440 else {
            NSSound.beep()
            return
        }
        dismiss()
        onConfirm?(minutes)
    }

    func control(_ control: NSControl, textView: NSTextView,
                 doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): confirm(); return true
        case #selector(NSResponder.cancelOperation(_:)): dismiss(); return true
        default: return false
        }
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }

    /// Clicou fora (outro app virou key): fecha sem iniciar nada.
    override func resignKey() {
        super.resignKey()
        guard acceptsResignKey else { return }
        dismiss()
    }

    // MARK: - Layout

    private func layoutContent() {
        let size = Self.panelSize
        let margin = HUDShadowView.margin
        let winSize = NSSize(width: size.width + 2 * margin, height: size.height + 2 * margin)
        let visible = Self.screenUnderMouse().visibleFrame
        let origin = NSPoint(x: visible.midX - winSize.width / 2,
                             y: visible.midY - winSize.height / 2)
        setFrame(NSRect(origin: origin, size: winSize), display: true)

        shadowView.frame = NSRect(origin: .zero, size: winSize)
        shadowView.needsDisplay = true
        effectView.frame = NSRect(x: margin, y: margin, width: size.width, height: size.height)
    }

    static func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    static func roundedMaskImage(radius: CGFloat) -> NSImage {
        let diameter = radius * 2 + 1
        let image = NSImage(size: NSSize(width: diameter, height: diameter), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
