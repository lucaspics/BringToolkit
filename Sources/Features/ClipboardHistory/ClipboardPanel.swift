import AppKit

/// HUD flutuante do histórico de clipboard. Não rouba foco (nonactivating),
/// então a colagem cai no app que estava em uso.
final class ClipboardPanel: NSPanel {
    private static let cornerRadius: CGFloat = 16

    var onSelectItem: ((Int) -> Void)? {
        didSet { listView.onSelectItem = onSelectItem }
    }

    var onHoverItem: ((Int) -> Void)? {
        didSet { listView.onHoverItem = onHoverItem }
    }

    private let effectView = NSVisualEffectView()
    private let titleLabel = NSTextField(labelWithString: "Histórico do Clipboard")
    private let listView = ClipboardListView()
    private let shadowView = HUDShadowView(cornerRadius: ClipboardPanel.cornerRadius)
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

        titleLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        titleLabel.textColor = .secondaryLabelColor

        // Container com margem transparente: shadowView atrás projeta a sombra, effectView na frente.
        let container = NSView()
        container.wantsLayer = true
        container.addSubview(shadowView)
        container.addSubview(effectView)
        contentView = container
        effectView.addSubview(titleLabel)
        effectView.addSubview(listView)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func present(items: [ClipboardItem], selectedIndex: Int) {
        titleLabel.stringValue = "Histórico do Clipboard  ·  \(SettingsStore.shared.clipboardCombo.displayString)"
        let listSize = listView.configure(items: items, selectedIndex: selectedIndex)
        let headerH: CGFloat = 30
        let size = NSSize(width: listSize.width, height: listSize.height + headerH)
        layout(to: size, headerH: headerH, listSize: listSize)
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
        listView.setSelected(selectedIndex)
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

    private func layout(to size: NSSize, headerH: CGFloat, listSize: NSSize) {
        let margin = HUDShadowView.margin
        let winSize = NSSize(width: size.width + 2 * margin, height: size.height + 2 * margin)
        let screen = screenUnderMouse()
        let visible = screen.visibleFrame
        let origin = NSPoint(x: visible.midX - winSize.width / 2,
                             y: visible.midY - winSize.height / 2)
        setFrame(NSRect(origin: origin, size: winSize), display: true)

        shadowView.frame = NSRect(origin: .zero, size: winSize)
        shadowView.needsDisplay = true
        let contentFrame = NSRect(x: margin, y: margin, width: size.width, height: size.height)
        effectView.frame = contentFrame
        // effectView não é flipped: header no topo, lista embaixo.
        titleLabel.frame = NSRect(x: 16, y: size.height - headerH + 8,
                                  width: size.width - 32, height: 16)
        listView.frame = NSRect(x: 0, y: 0, width: listSize.width, height: listSize.height)
    }

    private func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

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
}

/// Lista vertical de itens do histórico.
final class ClipboardListView: NSView {
    var onSelectItem: ((Int) -> Void)?
    var onHoverItem: ((Int) -> Void)?

    private var rows: [ClipboardRowView] = []
    private var selectedIndex = 0

    private let listWidth: CGFloat = 460
    private let rowH: CGFloat = 60
    private let gap: CGFloat = 6
    private let pad: CGFloat = 12

    override var isFlipped: Bool { true }

    func configure(items: [ClipboardItem], selectedIndex: Int) -> NSSize {
        rows.forEach { $0.removeFromSuperview() }
        rows.removeAll()
        self.selectedIndex = selectedIndex

        for (i, item) in items.enumerated() {
            let y = pad + CGFloat(i) * (rowH + gap)
            let row = ClipboardRowView(frame: NSRect(x: pad, y: y,
                                                     width: listWidth - 2 * pad, height: rowH))
            row.configure(index: i, item: item)
            row.isSelected = (i == selectedIndex)
            row.onClick = { [weak self] in self?.onSelectItem?(i) }
            row.onHover = { [weak self] in self?.onHoverItem?(i) }
            addSubview(row)
            rows.append(row)
        }

        let height = pad * 2 + CGFloat(items.count) * rowH
            + CGFloat(max(0, items.count - 1)) * gap
        return NSSize(width: listWidth, height: height)
    }

    func setSelected(_ index: Int) {
        guard index >= 0, index < rows.count else { return }
        if selectedIndex >= 0, selectedIndex < rows.count {
            rows[selectedIndex].isSelected = false
        }
        selectedIndex = index
        rows[index].isSelected = true
    }
}

/// Uma linha: badge numérico + preview (texto ou miniatura de imagem).
final class ClipboardRowView: NSView {
    var onClick: (() -> Void)?
    var onHover: (() -> Void)?
    var isSelected = false { didSet { needsDisplay = true } }

    private let badge = NSTextField(labelWithString: "")
    private let preview = NSTextField(labelWithString: "")
    private let thumb = NSImageView()
    private let saveButton = NSButton(title: "Salvar no desktop", target: nil, action: nil)
    private var currentImage: NSImage?
    private static let saveButtonWidth: CGFloat = 140

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        badge.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        badge.textColor = .secondaryLabelColor
        badge.alignment = .center
        addSubview(badge)

        thumb.imageScaling = .scaleProportionallyUpOrDown
        thumb.wantsLayer = true
        thumb.layer?.cornerRadius = 4
        thumb.layer?.masksToBounds = true
        addSubview(thumb)

        preview.font = .systemFont(ofSize: 13)
        preview.textColor = .labelColor
        preview.lineBreakMode = .byTruncatingTail
        preview.maximumNumberOfLines = 2
        preview.cell?.truncatesLastVisibleLine = true
        addSubview(preview)

        saveButton.bezelStyle = .rounded
        saveButton.controlSize = .small
        saveButton.font = .systemFont(ofSize: 11)
        saveButton.target = self
        saveButton.action = #selector(saveToDesktop)
        saveButton.isHidden = true
        addSubview(saveButton)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) não implementado") }

    override func layout() {
        super.layout()
        let badgeW: CGFloat = 26
        badge.frame = NSRect(x: 4, y: (bounds.height - 18) / 2, width: badgeW, height: 18)

        let contentX = badgeW + 12
        if thumb.isHidden {
            // Texto: mede a altura real (até 2 linhas) e centraliza verticalmente.
            let availW = bounds.width - contentX - 12
            let textH = min(measuredTextHeight(width: availW), twoLineHeight)
            preview.frame = NSRect(x: contentX, y: (bounds.height - textH) / 2,
                                   width: availW, height: textH)
        } else {
            let tW: CGFloat = 84, tH: CGFloat = 44
            thumb.frame = NSRect(x: contentX, y: (bounds.height - tH) / 2, width: tW, height: tH)
            let px = contentX + tW + 12
            // Imagem: botão "Salvar no desktop" fixo à direita; preview no meio.
            let btnW = Self.saveButtonWidth
            let btnX = bounds.width - 12 - btnW
            saveButton.frame = NSRect(x: btnX, y: (bounds.height - 22) / 2, width: btnW, height: 22)
            preview.frame = NSRect(x: px, y: (bounds.height - 18) / 2,
                                   width: max(0, btnX - px - 8), height: 18)
        }
    }

    func configure(index: Int, item: ClipboardItem) {
        badge.stringValue = index < 9 ? "\(index + 1)" : "0"
        switch item {
        case .text:
            thumb.isHidden = true
            thumb.image = nil
            saveButton.isHidden = true
            currentImage = nil
        case .image(let img):
            thumb.isHidden = false
            thumb.image = img
            saveButton.isHidden = false
            saveButton.title = "Salvar no desktop"
            currentImage = img
        }
        preview.stringValue = item.previewText
        needsLayout = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isSelected else { return }
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
        NSColor.controlAccentColor.withAlphaComponent(0.30).setFill()
        path.fill()
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    /// Salva a imagem do item como PNG no Desktop (não fecha o HUD).
    @objc private func saveToDesktop() {
        guard let image = currentImage,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            NSSound.beep(); return
        }
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'às' HH.mm.ss"
        let url = desktop.appendingPathComponent("Clipboard \(formatter.string(from: Date())).png")

        do {
            try png.write(to: url)
            saveButton.title = "Salvo ✓"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
                self?.saveButton.title = "Salvar no desktop"
            }
        } catch {
            NSSound.beep()
        }
    }

    // Hover: destaca a linha sob o cursor.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) {
        onHover?()
    }

    // MARK: - Medição de texto

    private var twoLineHeight: CGFloat {
        guard let font = preview.font else { return 34 }
        return NSLayoutManager().defaultLineHeight(for: font) * 2 + 2
    }

    private func measuredTextHeight(width: CGFloat) -> CGFloat {
        guard let font = preview.font, width > 0 else { return 18 }
        let attributed = NSAttributedString(string: preview.stringValue, attributes: [.font: font])
        let rect = attributed.boundingRect(
            with: NSSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        return ceil(rect.height)
    }
}
