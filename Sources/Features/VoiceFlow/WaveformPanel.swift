import AppKit

/// HUD flutuante do ditado: ícone de microfone + ondas responsivas + status/parcial.
/// Não rouba foco (nonactivating) — o app em foco continua sendo o destino do texto.
/// Aparece no centro-inferior da tela sob o mouse (estilo ditado do macOS).
final class WaveformPanel: NSPanel {
    private static let cornerRadius: CGFloat = 16
    private static let panelSize = NSSize(width: 300, height: 76)

    private let effectView = NSVisualEffectView()
    private let shadowView = HUDShadowView(cornerRadius: WaveformPanel.cornerRadius)
    private let micIcon = NSImageView()
    private let xIcon = NSImageView()
    private let waveformView = WaveformView()
    private let statusLabel = NSTextField(labelWithString: "")
    private var autoDismiss: Timer?
    private var wantVisible = false
    private static let fadeDuration: TimeInterval = 0.16

    init() {
        super.init(contentRect: .zero,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)

        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        // A sombra vem de uma layer (shadowView), não da janela: a sombra de janela
        // com maskImage arredondado deixa um fio preto de 1px no contorno.
        hasShadow = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        effectView.material = .hudWindow
        effectView.state = .active
        effectView.blendingMode = .behindWindow
        effectView.maskImage = Self.roundedMaskImage(radius: Self.cornerRadius)

        // Container com margem transparente: shadowView atrás projeta a sombra, effectView na frente.
        let container = NSView()
        container.wantsLayer = true
        container.addSubview(shadowView)
        container.addSubview(effectView)
        contentView = container

        micIcon.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: "Microfone")?
            .withSymbolConfiguration(.init(pointSize: 16, weight: .medium))
        micIcon.contentTintColor = .controlAccentColor
        effectView.addSubview(micIcon)

        xIcon.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Sem microfone")?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .bold))
        xIcon.contentTintColor = .systemRed
        xIcon.isHidden = true
        effectView.addSubview(xIcon)

        effectView.addSubview(waveformView)

        statusLabel.font = .systemFont(ofSize: 11, weight: .medium)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.alignment = .center
        statusLabel.lineBreakMode = .byTruncatingHead   // parcial longo: mostra o fim
        statusLabel.maximumNumberOfLines = 1
        effectView.addSubview(statusLabel)
    }

    /// Máscara arredondada redimensionável (cap insets) para o NSVisualEffectView.
    private static func roundedMaskImage(radius: CGFloat) -> NSImage {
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

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // MARK: - API

    func present() {
        autoDismiss?.invalidate()
        setNormalAppearance()
        waveformView.reset()
        setStatus("Ouvindo…")
        layoutContent()
        waveformView.startAnimating()
        fadeIn()
    }

    /// Estado de erro: nenhum microfone disponível. Mostra o mic vermelho + X e some sozinho.
    func presentNoMicrophone() {
        presentError("Nenhum microfone detectado")
    }

    /// Estado de erro genérico (mic vermelho + X + mensagem curta), some sozinho.
    func presentError(_ message: String) {
        autoDismiss?.invalidate()
        waveformView.stopAnimating()
        waveformView.isHidden = true
        micIcon.contentTintColor = .systemRed
        xIcon.isHidden = false
        statusLabel.textColor = .systemRed
        statusLabel.stringValue = message
        layoutErrorContent()
        fadeIn()
        autoDismiss = Timer.scheduledTimer(withTimeInterval: 1.8, repeats: false) { [weak self] _ in
            self?.dismiss()
        }
    }

    /// Aparece com fade-in. Reverte um fade-out em curso sem piscar.
    private func fadeIn() {
        wantVisible = true
        if !isVisible { alphaValue = 0 }
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.fadeDuration
            self.animator().alphaValue = 1
        }
    }

    private func setNormalAppearance() {
        micIcon.contentTintColor = .controlAccentColor
        xIcon.isHidden = true
        waveformView.isHidden = false
        statusLabel.textColor = .secondaryLabelColor
    }

    func push(level: Float) {
        waveformView.push(level: level)
    }

    /// Texto sob as ondas: "Ouvindo…", parcial da transcrição ou "Transcrevendo…".
    func setStatus(_ text: String) {
        statusLabel.stringValue = text
    }

    /// Estado pós-soltar: congela as ondas enquanto finaliza a transcrição.
    func showProcessing() {
        waveformView.frozen = true
        setStatus("Transcrevendo…")
    }

    func dismiss() {
        autoDismiss?.invalidate()
        wantVisible = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = Self.fadeDuration
            self.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            // Só esconde de fato se ninguém pediu para reaparecer no meio do fade.
            guard let self, !self.wantVisible else { return }
            self.waveformView.stopAnimating()
            self.orderOut(nil)
        })
    }

    // MARK: - Layout

    private func layoutContent() {
        let size = Self.panelSize
        let margin = HUDShadowView.margin
        let winSize = NSSize(width: size.width + 2 * margin, height: size.height + 2 * margin)
        let screen = screenUnderMouse()
        let visible = screen.visibleFrame
        // Centro-inferior, como o ditado nativo (a margem da sombra é descontada da origem).
        let origin = NSPoint(x: visible.midX - winSize.width / 2,
                             y: visible.minY + 96 - margin)
        setFrame(NSRect(origin: origin, size: winSize), display: true)

        shadowView.frame = NSRect(origin: .zero, size: winSize)
        shadowView.needsDisplay = true
        effectView.frame = NSRect(x: margin, y: margin, width: size.width, height: size.height)

        let pad: CGFloat = 14
        let labelH: CGFloat = 16
        micIcon.frame = NSRect(x: pad, y: (size.height + labelH) / 2 - 11, width: 22, height: 22)
        waveformView.frame = NSRect(x: pad + 30, y: labelH + 12,
                                    width: size.width - (pad + 30) - pad,
                                    height: size.height - labelH - 22)
        statusLabel.frame = NSRect(x: pad, y: 8, width: size.width - 2 * pad, height: labelH)
    }

    /// Layout do estado de erro: posiciona o painel e centraliza VERTICALMENTE o grupo
    /// (ícones em cima, texto embaixo) — effectView não é flipped, então y maior = mais alto.
    private func layoutErrorContent() {
        layoutContent()
        let size = Self.panelSize
        let pad: CGFloat = 14
        let micW: CGFloat = 22, iconsH: CGFloat = 22, xW: CGFloat = 16, gap: CGFloat = 8
        let labelH: CGFloat = 16, vspacing: CGFloat = 6

        let groupH = iconsH + vspacing + labelH
        let bottom = (size.height - groupH) / 2
        let labelY = bottom
        let iconsY = bottom + labelH + vspacing

        let groupW = micW + gap + xW
        let groupX = (size.width - groupW) / 2
        micIcon.frame = NSRect(x: groupX, y: iconsY, width: micW, height: iconsH)
        xIcon.frame = NSRect(x: groupX + micW + gap, y: iconsY + (iconsH - 16) / 2, width: xW, height: 16)
        statusLabel.frame = NSRect(x: pad, y: labelY, width: size.width - 2 * pad, height: labelH)
    }

    private func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }
}
