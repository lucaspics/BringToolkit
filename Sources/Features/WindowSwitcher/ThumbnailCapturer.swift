import AppKit
import ScreenCaptureKit

/// Captura a imagem de uma janela específica via ScreenCaptureKit (macOS 14+).
/// Requer permissão de Gravação de Tela; sem ela, retorna nil (o HUD usa o ícone como placeholder).
enum ThumbnailCapturer {

    static func capture(windowID: CGWindowID, maxDimension: CGFloat) async -> NSImage? {
        do {
            let content = try await SCShareableContent.current
            guard let scWindow = content.windows.first(where: { $0.windowID == windowID }) else {
                return nil
            }

            let filter = SCContentFilter(desktopIndependentWindow: scWindow)
            let config = SCStreamConfiguration()

            let w = scWindow.frame.width
            let h = scWindow.frame.height
            let scale = min(1.0, maxDimension / max(w, h))
            config.width = max(1, Int(w * scale))
            config.height = max(1, Int(h * scale))
            config.showsCursor = false
            config.scalesToFit = true

            let cgImage = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
            return NSImage(cgImage: cgImage,
                           size: NSSize(width: cgImage.width, height: cgImage.height))
        } catch {
            NSLog("[BringToolkit] Falha ao capturar thumbnail (\(windowID)): \(error.localizedDescription)")
            return nil
        }
    }
}
