import AppKit

/// Sombra suave DESENHADA (NSShadow) para os HUDs arredondados.
///
/// A sombra de janela (`hasShadow`) com o `maskImage` arredondado deixa um fio preto sólido
/// de 1px no contorno. Aqui a sombra é desenhada à mão: a view preenche a janela inteira e
/// projeta apenas a sombra de um retângulo arredondado interno (o preenchimento em si fica
/// recortado para fora, invisível). Em troca, precisa de uma margem transparente em volta do
/// conteúdo para a sombra caber.
final class HUDShadowView: NSView {
    /// Margem transparente reservada em volta do conteúdo para a sombra caber.
    static let margin: CGFloat = 36

    private let cornerRadius: CGFloat

    init(cornerRadius: CGFloat) {
        self.cornerRadius = cornerRadius
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) não implementado") }

    override var isFlipped: Bool { false }
    override var allowsVibrancy: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: Self.margin, dy: Self.margin)
        guard rect.width > 0, rect.height > 0 else { return }
        let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)

        NSGraphicsContext.saveGraphicsState()
        // Clip even-odd = tudo dentro da janela MENOS o retângulo arredondado. O
        // preenchimento fica recortado (invisível); só a sombra que ele projeta na margem aparece.
        let clip = NSBezierPath(rect: bounds)
        clip.append(path)
        clip.windingRule = .evenOdd
        clip.setClip()

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.55)
        shadow.shadowBlurRadius = 24
        shadow.shadowOffset = NSSize(width: 0, height: -7)
        shadow.set()
        NSColor.black.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}
