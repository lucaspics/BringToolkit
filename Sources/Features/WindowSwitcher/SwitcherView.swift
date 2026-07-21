import AppKit

/// Grade de células (miniatura + ícone + título) com destaque da seleção.
final class SwitcherView: NSView {
    /// Clique numa célula (seleciona e ativa a janela).
    var onSelectItem: ((Int) -> Void)?
    /// Hover numa célula (só destaca).
    var onHoverItem: ((Int) -> Void)?

    private var cells: [CellView] = []
    private var selectedIndex = 0

    // Métricas do layout.
    private let cellW: CGFloat = 260
    private let thumbH: CGFloat = 168
    private let labelH: CGFloat = 30
    private var cellH: CGFloat { thumbH + labelH }
    private let gap: CGFloat = 16
    private let pad: CGFloat = 24

    override var isFlipped: Bool { true }

    /// Constrói as células e devolve o tamanho total necessário para o painel.
    func configure(windows: [WindowInfo], selectedIndex: Int) -> NSSize {
        cells.forEach { $0.removeFromSuperview() }
        cells.removeAll()
        self.selectedIndex = selectedIndex

        let n = max(windows.count, 1)
        let maxContentW = (NSScreen.main?.frame.width ?? 1440) * 0.92
        let maxCols = max(1, Int((maxContentW - 2 * pad + gap) / (cellW + gap)))
        let cols = max(1, min(n, maxCols))
        let rows = Int(ceil(Double(n) / Double(cols)))

        let contentW = CGFloat(cols) * cellW + CGFloat(cols - 1) * gap + 2 * pad
        let contentH = CGFloat(rows) * cellH + CGFloat(rows - 1) * gap + 2 * pad

        for (i, win) in windows.enumerated() {
            let col = i % cols
            let row = i / cols
            let x = pad + CGFloat(col) * (cellW + gap)
            let y = pad + CGFloat(row) * (cellH + gap)

            let cell = CellView(frame: NSRect(x: x, y: y, width: cellW, height: cellH))
            cell.thumbHeight = thumbH
            cell.configure(with: win)
            cell.isSelected = (i == selectedIndex)
            cell.onClick = { [weak self] in self?.onSelectItem?(i) }
            cell.onHover = { [weak self] in self?.onHoverItem?(i) }
            addSubview(cell)
            cells.append(cell)
        }

        return NSSize(width: contentW, height: contentH)
    }

    func setSelected(_ index: Int) {
        guard index >= 0, index < cells.count else { return }
        if selectedIndex >= 0, selectedIndex < cells.count {
            cells[selectedIndex].isSelected = false
        }
        selectedIndex = index
        cells[index].isSelected = true
    }

    func setThumbnail(_ image: NSImage?, at index: Int) {
        guard index >= 0, index < cells.count else { return }
        cells[index].setThumbnail(image)
    }
}

/// Célula individual: miniatura no topo, ícone do app + título embaixo.
final class CellView: NSView {
    var thumbHeight: CGFloat = 116
    var isSelected = false { didSet { needsDisplay = true } }
    var onClick: (() -> Void)?
    var onHover: (() -> Void)?

    private let thumbView = NSImageView()
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        thumbView.imageScaling = .scaleProportionallyUpOrDown
        thumbView.wantsLayer = true
        thumbView.layer?.cornerRadius = 6
        thumbView.layer?.masksToBounds = true
        addSubview(thumbView)

        iconView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(iconView)

        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.lineBreakMode = .byTruncatingTail
        label.alignment = .left
        label.textColor = .labelColor
        label.maximumNumberOfLines = 1
        label.cell?.truncatesLastVisibleLine = true
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) não implementado") }

    override func layout() {
        super.layout()
        let inset: CGFloat = 8
        thumbView.frame = NSRect(x: inset, y: inset,
                                 width: bounds.width - 2 * inset,
                                 height: thumbHeight - inset)
        let rowY = thumbHeight + 2
        iconView.frame = NSRect(x: inset, y: rowY, width: 18, height: 18)
        label.frame = NSRect(x: inset + 24, y: rowY,
                             width: bounds.width - 2 * inset - 24, height: 18)
    }

    func configure(with win: WindowInfo) {
        label.stringValue = win.title
        iconView.image = win.appIcon
        thumbView.image = win.thumbnail ?? win.appIcon // placeholder até a captura chegar
        needsLayout = true
    }

    func setThumbnail(_ image: NSImage?) {
        guard let image else { return }
        thumbView.image = image
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isSelected else { return }
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2),
                                xRadius: 10, yRadius: 10)
        NSColor.controlAccentColor.withAlphaComponent(0.30).setFill()
        path.fill()
        NSColor.controlAccentColor.setStroke()
        path.lineWidth = 2
        path.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    // Hover: destaca a célula sob o cursor.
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
}
