import AppKit

/// Conjuntos de remaps "estilo Windows" ativáveis por toggle nos Ajustes.
enum WindowsPreset: String, CaseIterable {
    case editing         // Ctrl+C/V/X/A/Z/Y
    case homeEnd         // Home/End → início/fim da linha
    case wordJump        // Ctrl+Seta → palavra
    case deleteFiles     // Delete → mover p/ Lixeira (só no Finder)
    case save            // Ctrl+S → salvar
    case activityMonitor // Ctrl+Shift+Esc → Activity Monitor
    case openFinder      // Cmd+E → Finder
    case openTerminal    // Cmd+Space → Terminal
    case windowSnap      // Shift+Cmd+Seta → min/max/metades

    var title: String {
        switch self {
        case .editing:         return "Atalhos de edição"
        case .homeEnd:         return "Home / End na linha"
        case .wordJump:        return "Ctrl + Seta salta palavra"
        case .deleteFiles:     return "Delete apaga arquivos"
        case .save:            return "Ctrl + S salva"
        case .activityMonitor: return "Ctrl + Shift + Esc"
        case .openFinder:      return "Cmd + E abre o Finder"
        case .openTerminal:    return "Cmd + Space abre o Terminal"
        case .windowSnap:      return "Shift + Cmd + Seta (janelas)"
        }
    }

    var subtitle: String {
        switch self {
        case .editing:         return "Ctrl + C / V / X / A / Z / Y = copiar, colar, recortar, selecionar tudo, desfazer, refazer."
        case .homeEnd:         return "Home e End vão para o início e o fim da linha (com Shift, seleciona)."
        case .wordJump:        return "Ctrl + ← / → movem por palavra (com Shift, seleciona)."
        case .deleteFiles:     return "No Finder, ⌦ move o item para a Lixeira (não dispara ao renomear)."
        case .save:            return "Ctrl + S funciona como salvar (⌘S)."
        case .activityMonitor: return "Abre o Monitor de Atividade."
        case .openFinder:      return "Abre uma janela do Finder. ⚠️ substitui o ⌘E (ejetar) dos apps."
        case .openTerminal:    return "Abre o Terminal. ⚠️ conflita com o Spotlight — desligue ⌘Space do Spotlight nos Ajustes do Sistema."
        case .windowSnap:      return "↑ maximiza, ↓ minimiza, ← / → metades. ⚠️ substitui a seleção de texto em ⇧⌘←/→."
        }
    }

    var rules: [RemapRule] {
        switch self {
        case .editing:
            return [
                rule(8,  ctrl, 8,  cmd),                 // ⌃C → ⌘C
                rule(9,  ctrl, 9,  cmd),                 // ⌃V → ⌘V
                rule(7,  ctrl, 7,  cmd),                 // ⌃X → ⌘X
                rule(0,  ctrl, 0,  cmd),                 // ⌃A → ⌘A
                rule(6,  ctrl, 6,  cmd),                 // ⌃Z → ⌘Z (desfazer)
                rule(16, ctrl, 6,  cmdShift),            // ⌃Y → ⌘⇧Z (refazer)
            ]
        case .homeEnd:
            return [
                rule(115, none, 123, cmd),               // Home → ⌘←
                rule(119, none, 124, cmd),               // End  → ⌘→
            ]
        case .wordJump:
            return [
                rule(123, ctrl, 123, opt),               // ⌃← → ⌥←
                rule(124, ctrl, 124, opt),               // ⌃→ → ⌥→
            ]
        case .deleteFiles:
            return [
                rule(117, none, 51, cmd, onlyBundleID: "com.apple.finder", skipEditing: true),  // ⌦ → ⌘⌫ (Finder)
            ]
        case .save:
            return [
                rule(1, ctrl, 1, cmd),                   // ⌃S → ⌘S
            ]
        case .activityMonitor, .openFinder, .openTerminal, .windowSnap:
            return []   // são ações (ver actionBindings)
        }
    }

    /// Atalhos de ação (lançar app, gerenciar janela). Match exato de modificadores.
    var actionBindings: [ActionBinding] {
        switch self {
        case .activityMonitor:
            return [ActionBinding(keyCode: 53, mods: [.maskControl, .maskShift], action: .activityMonitor)]   // ⌃⇧Esc
        case .openFinder:
            return [ActionBinding(keyCode: 14, mods: [.maskCommand], action: .openFinder)]                     // ⌘E
        case .openTerminal:
            return [ActionBinding(keyCode: 49, mods: [.maskCommand], action: .openTerminal)]                   // ⌘Space
        case .windowSnap:
            return [
                ActionBinding(keyCode: 126, mods: [.maskCommand, .maskShift], action: .windowMaximize),   // ⇧⌘↑
                ActionBinding(keyCode: 125, mods: [.maskCommand, .maskShift], action: .windowMinimize),    // ⇧⌘↓
                ActionBinding(keyCode: 123, mods: [.maskCommand, .maskShift], action: .windowLeftHalf),     // ⇧⌘←
                ActionBinding(keyCode: 124, mods: [.maskCommand, .maskShift], action: .windowRightHalf),    // ⇧⌘→
            ]
        default:
            return []
        }
    }

    // MARK: - Helpers

    private var none: UInt { 0 }
    private var cmd: UInt { NSEvent.ModifierFlags.command.rawValue }
    private var ctrl: UInt { NSEvent.ModifierFlags.control.rawValue }
    private var opt: UInt { NSEvent.ModifierFlags.option.rawValue }
    private var cmdShift: UInt { NSEvent.ModifierFlags([.command, .shift]).rawValue }

    private func rule(_ fromKey: UInt16, _ fromMods: UInt,
                      _ toKey: UInt16, _ toMods: UInt,
                      onlyBundleID: String? = nil, skipEditing: Bool = false) -> RemapRule {
        RemapRule(from: KeyCombo(keyCode: fromKey, modifiers: fromMods),
                  to: KeyCombo(keyCode: toKey, modifiers: toMods),
                  onlyBundleID: onlyBundleID, skipWhenEditingText: skipEditing)
    }
}
