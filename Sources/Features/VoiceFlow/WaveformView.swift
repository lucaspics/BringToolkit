import AppKit

/// Barras de áudio responsivas ao microfone, estilo ditado.
/// O nível chega via `push(level:)`; um timer ~60fps rola o histórico de níveis
/// (com suavização de ataque rápido e decaimento lento) e redesenha as barras.
final class WaveformView: NSView {
    private static let barCount = 32

    private var history = [CGFloat](repeating: 0, count: WaveformView.barCount)
    private var latest: CGFloat = 0
    private var smoothed: CGFloat = 0
    private var timer: Timer?

    /// Congela a animação (estado "transcrevendo…") mantendo o último desenho, esmaecido.
    var frozen = false {
        didSet { needsDisplay = true }
    }

    /// Nível 0–1 vindo do recorder (main thread).
    func push(level: Float) {
        latest = CGFloat(level)
    }

    func startAnimating() {
        guard timer == nil else { return }
        frozen = false
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopAnimating() {
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        history = [CGFloat](repeating: 0, count: Self.barCount)
        latest = 0
        smoothed = 0
        frozen = false
        needsDisplay = true
    }

    private func tick() {
        guard !frozen else { return }
        // Ataque rápido (sobe na hora), decaimento lento (desce suave).
        smoothed = latest > smoothed ? latest : max(latest, smoothed * 0.82)
        history.removeFirst()
        history.append(smoothed)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let n = Self.barCount
        let gap: CGFloat = 3
        let barW = (bounds.width - gap * CGFloat(n - 1)) / CGFloat(n)
        guard barW > 0 else { return }

        let maxH = bounds.height
        let minH: CGFloat = 3
        let accent = NSColor.controlAccentColor

        for (i, level) in history.enumerated() {
            let h = max(minH, level * maxH)
            let x = CGFloat(i) * (barW + gap)
            let rect = NSRect(x: x, y: (bounds.height - h) / 2, width: barW, height: h)

            // Barras mais recentes (à direita) mais opacas; congelado esmaece tudo.
            let recency = 0.35 + 0.65 * CGFloat(i) / CGFloat(n - 1)
            let alpha = frozen ? 0.25 : recency
            accent.withAlphaComponent(alpha).setFill()
            NSBezierPath(roundedRect: rect, xRadius: barW / 2, yRadius: barW / 2).fill()
        }
    }
}
