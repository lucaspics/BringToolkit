import ServiceManagement
import Foundation

/// Registra/desregistra o app nos Itens de Início do macOS (abre junto com o sistema).
/// Usa a API moderna `SMAppService` (macOS 13+).
enum LoginItemManager {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            return true
        } catch {
            NSLog("[BringToolkit] Falha ao alterar Item de Início: \(error.localizedDescription)")
            return false
        }
    }
}
