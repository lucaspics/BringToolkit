import AppKit

/// Contagem regressiva discreta no canto superior direito: 🌙 mm:ss + botão para cancelar.
/// Não rouba foco (nonactivating) — só aceita o clique no X.
final class SleepTimerHUD: NSPanel {
    private static let cornerRadius: CGFloat = 12
    private static let height: CGFloat = 34
    private static let fadeDuration: TimeInterval = 0.16

    var onCancel: (() -> Void)?

    private let effectView = NSVisualEffectView()
    private let shadowView = HUDShadowView(cornerRadius: SleepTimerHUD.cornerRadius)
    private let icon = NSImageView()
    private let timeLabel = NSTextField(labelWithString: "")
    private let cancelButton = NSButton()
    private var wantVisible = false
    /// Largura já aplicada — só refaz o layout quando o texto muda de tamanho (mm:ss → h:mm:ss).
    private var currentTextLength = 0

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
        effectView.maskImage = SleepTimerPromptPanel.roundedMaskImage(radius: Self.cornerRadius)

        let container = NSView()
        container.wantsLayer = true
        container.addSubview(shadowView)
        container.addSubview(effectView)
        contentView = container

        icon.image = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: "Timer de sleep")?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        icon.contentTintColor = .secondaryLabelColor
        effectView.addSubview(icon)

        timeLabel.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        timeLabel.textColor = .labelColor
        effectView.addSubview(timeLabel)

        cancelButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Cancelar")?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        cancelButton.isBordered = false
        cancelButton.contentTintColor = .tertiaryLabelColor
        cancelButton.target = self
        cancelButton.action = #selector(cancelPressed)
        cancelButton.toolTip = "Cancelar o timer de sleep"
        effectView.addSubview(cancelButton)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // MARK: - API

    func present(remaining: TimeInterval) {
        currentTextLength = 0
        update(remaining: remaining)
        wantVisible = true
        if !isVisible { alphaValue = 0 }
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.fadeDuration
            self.animator().alphaValue = 1
        }
    }

    func update(remaining: TimeInterval) {
        let text = Self.format(remaining)
        timeLabel.stringValue = text
        // Último minuto em vermelho, para não passar batido.
        timeLabel.textColor = remaining <= 60 ? .systemRed : .labelColor
        if text.count != currentTextLength {
            currentTextLength = text.count
            layoutContent(text: text)
        }
    }

    func dismiss() {
        wantVisible = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = Self.fadeDuration
            self.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, !self.wantVisible else { return }
            self.orderOut(nil)
        })
    }

    @objc private func cancelPressed() { onCancel?() }

    // MARK: - Layout

    private static func format(_ remaining: TimeInterval) -> String {
        let total = Int(remaining.rounded(.up))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s)
                     : String(format: "%02d:%02d", m, s)
    }

    private func layoutContent(text: String) {
        let pad: CGFloat = 12, iconW: CGFloat = 16, gap: CGFloat = 7, closeW: CGFloat = 16
        let font = timeLabel.font ?? .systemFont(ofSize: 14)
        let textW = ceil(NSAttributedString(string: text, attributes: [.font: font]).size().width) + 2
        let size = NSSize(width: pad + iconW + gap + textW + gap + closeW + pad, height: Self.height)

        let margin = HUDShadowView.margin
        let winSize = NSSize(width: size.width + 2 * margin, height: size.height + 2 * margin)
        let visible = SleepTimerPromptPanel.screenUnderMouse().visibleFrame
        // Canto superior direito, encostado na área útil (a margem da sombra é descontada).
        let origin = NSPoint(x: visible.maxX - winSize.width + margin - 12,
                             y: visible.maxY - winSize.height + margin - 8)
        setFrame(NSRect(origin: origin, size: winSize), display: true)

        shadowView.frame = NSRect(origin: .zero, size: winSize)
        shadowView.needsDisplay = true
        effectView.frame = NSRect(x: margin, y: margin, width: size.width, height: size.height)

        let midY = (size.height - iconW) / 2
        icon.frame = NSRect(x: pad, y: midY, width: iconW, height: iconW)
        timeLabel.frame = NSRect(x: pad + iconW + gap, y: (size.height - 17) / 2, width: textW, height: 17)
        cancelButton.frame = NSRect(x: size.width - pad - closeW, y: midY, width: closeW, height: iconW)
    }
}
