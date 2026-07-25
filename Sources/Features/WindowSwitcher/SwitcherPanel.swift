import AppKit

/// HUD flutuante translúcido que hospeda a SwitcherView.
/// Não rouba foco (nonactivating) — a navegação vem do event tap global.
final class SwitcherPanel: NSPanel {
    private static let cornerRadius: CGFloat = 18

    var onSelectItem: ((Int) -> Void)? {
        didSet { switcherView.onSelectItem = onSelectItem }
    }
    var onHoverItem: ((Int) -> Void)? {
        didSet { switcherView.onHoverItem = onHoverItem }
    }

    private let effectView = NSVisualEffectView()
    private let switcherView = SwitcherView()
    private let shadowView = HUDShadowView(cornerRadius: SwitcherPanel.cornerRadius)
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
        // Recorta o material inteiro (inclusive a borda) no formato arredondado.
        // Usar maskImage evita o retângulo reto que o layer.cornerRadius deixa por cima.
        effectView.maskImage = Self.roundedMaskImage(radius: Self.cornerRadius)

        // Container com margem transparente: shadowView atrás projeta a sombra, effectView na frente.
        let container = NSView()
        container.wantsLayer = true
        container.addSubview(shadowView)
        container.addSubview(effectView)
        contentView = container
        effectView.addSubview(switcherView)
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

    func present(windows: [WindowInfo], selectedIndex: Int) {
        let size = switcherView.configure(windows: windows, selectedIndex: selectedIndex)
        layout(to: size)
        fadeIn()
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

    func update(selectedIndex: Int) {
        switcherView.setSelected(selectedIndex)
    }

    func updateThumbnail(_ image: NSImage?, at index: Int) {
        switcherView.setThumbnail(image, at: index)
    }

    func dismiss() {
        wantVisible = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = Self.fadeDuration
            self.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            // Só esconde de fato se ninguém pediu para reaparecer no meio do fade.
            guard let self, !self.wantVisible else { return }
            self.orderOut(nil)
        })
    }

    private func layout(to size: NSSize) {
        let margin = HUDShadowView.margin
        let winSize = NSSize(width: size.width + 2 * margin, height: size.height + 2 * margin)
        let screen = screenUnderMouse()
        let visible = screen.frame
        let origin = NSPoint(x: visible.midX - winSize.width / 2,
                             y: visible.midY - winSize.height / 2)
        setFrame(NSRect(origin: origin, size: winSize), display: true)

        shadowView.frame = NSRect(origin: .zero, size: winSize)
        shadowView.needsDisplay = true
        effectView.frame = NSRect(x: margin, y: margin, width: size.width, height: size.height)
        switcherView.frame = NSRect(origin: .zero, size: size)
    }

    private func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }
}
