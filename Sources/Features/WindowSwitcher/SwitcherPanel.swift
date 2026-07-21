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

    init() {
        super.init(contentRect: .zero,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)

        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        effectView.material = .hudWindow
        effectView.state = .active
        effectView.blendingMode = .behindWindow
        // Recorta o material inteiro (inclusive a borda) no formato arredondado.
        // Usar maskImage evita o retângulo reto que o layer.cornerRadius deixa por cima.
        effectView.maskImage = Self.roundedMaskImage(radius: Self.cornerRadius)

        contentView = effectView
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
        orderFrontRegardless()
    }

    func update(selectedIndex: Int) {
        switcherView.setSelected(selectedIndex)
    }

    func updateThumbnail(_ image: NSImage?, at index: Int) {
        switcherView.setThumbnail(image, at: index)
    }

    func dismiss() {
        orderOut(nil)
    }

    private func layout(to size: NSSize) {
        let screen = screenUnderMouse()
        let visible = screen.frame
        let origin = NSPoint(x: visible.midX - size.width / 2,
                             y: visible.midY - size.height / 2)
        setFrame(NSRect(origin: origin, size: size), display: true)
        effectView.frame = NSRect(origin: .zero, size: size)
        switcherView.frame = NSRect(origin: .zero, size: size)
    }

    private func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }
}
