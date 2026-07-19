import Foundation

/// Um módulo do BringToolkit. Cada recurso (window switcher, clipboard, …)
/// implementa este protocolo e é registrado no `AppDelegate`.
protocol Feature: AnyObject {
    /// Nome legível para logs e menu.
    var name: String { get }

    /// Inicia o módulo: registra atalhos, observers, etc.
    func start()
}
