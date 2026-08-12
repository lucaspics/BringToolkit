import AppKit

/// Presets "estilo Windows" ativáveis por toggle nos Ajustes.
///
/// Os presets de **navegação/edição de texto** (Home/End, Ctrl+seta, Ctrl+C/V…, Ctrl+S)
/// foram removidos: fazê-los se comportar bem em toda a variedade de apps (Catalyst,
/// Electron, terminais, IDEs, VMs, remote desktop…) é um problema de domínio que o
/// **Karabiner-Elements** já resolve de forma madura. Aqui ficam só remaps de **ação**
/// (janela, lançar app) e o Delete do Finder, que não brigam com edição de texto.
enum WindowsPreset: String, CaseIterable {
    case deleteFiles     // Delete → mover p/ Lixeira (só no Finder)
    case activityMonitor // Ctrl+Shift+Esc → Activity Monitor
    case openFinder      // Cmd+E → Finder
    case openLaunchpad   // Cmd+Space → Launchpad
    case windowSnap      // Shift+Cmd+Seta → min/max/metades
    case showDesktop     // Cmd+D → exibir a Mesa
    case screenshotClip  // Cmd+Shift+S → captura de seleção para o clipboard
    case sleepMac        // Cmd+L → põe o Mac em sleep (equivalente ao Win+L)
    case sleepTimer      // Cmd+Shift+L → contagem regressiva até o sleep

    var title: String {
        switch self {
        case .deleteFiles:     return "Delete apaga arquivos"
        case .activityMonitor: return "Ctrl + Shift + Esc"
        case .openFinder:      return "Cmd + E abre o Finder"
        case .openLaunchpad:   return "Cmd + Space abre o Launchpad"
        case .windowSnap:      return "Option + Command + Seta (janelas)"
        case .showDesktop:     return "Cmd + D exibe o Desktop"
        case .screenshotClip:  return "Cmd + Shift + S captura tela"
        case .sleepMac:        return "Cmd + L põe o Mac em Sleep"
        case .sleepTimer:      return "Cmd + Shift + L agenda o Sleep"
        }
    }

    var subtitle: String {
        switch self {
        case .deleteFiles:     return "No Finder, ⌦ move o item para a Lixeira (não dispara ao renomear)."
        case .activityMonitor: return "Abre o Monitor de Atividade."
        case .openFinder:      return "Abre o Finder. ⚠️ substitui o ⌘E (ejetar) dos apps."
        case .openLaunchpad:   return "Abre o Launchpad. ⚠️ conflita com o Spotlight — desligue ⌘Space do Spotlight nos Ajustes do Sistema."
        case .windowSnap:      return "⌥⌘↑ maximiza, ⌥⌘↓ minimiza, ⌥⌘← / ⌥⌘→ metades. ⚠️ conflita com trocar de aba no Chrome (⌥⌘←/→) — ponha o Chrome nas Exceções se usar."
        case .showDesktop:     return "⌘D mostra a Mesa (aperte de novo para voltar). ⚠️ substitui o ⌘D dos apps (duplicar, favoritar…)."
        case .screenshotClip:  return "⌘⇧S seleciona uma área da tela e copia para o clipboard. ⚠️ substitui o ⌘⇧S (salvar como) de alguns apps."
        case .sleepMac:        return "⌘L adormece o Mac na hora (como o ⊞L do Windows). ⚠️ substitui o ⌘L dos apps (barra de endereço no navegador, criar alias no Finder) — use as Exceções nesses apps."
        case .sleepTimer:      return "⌘⇧L pergunta em quantos minutos dormir e mostra a contagem no canto da tela. Aperte de novo (ou clique no X do contador) para cancelar."
        }
    }

    var rules: [RemapRule] {
        switch self {
        case .deleteFiles:
            return [
                rule(117, none, 51, cmd, onlyBundleID: "com.apple.finder", skipEditing: true),  // ⌦ → ⌘⌫ (Finder)
            ]
        case .activityMonitor, .openFinder, .openLaunchpad, .windowSnap, .showDesktop,
             .screenshotClip, .sleepMac, .sleepTimer:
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
        case .openLaunchpad:
            return [ActionBinding(keyCode: 49, mods: [.maskCommand], action: .openLaunchpad)]                  // ⌘Space
        case .windowSnap:
            return [
                ActionBinding(keyCode: 126, mods: [.maskAlternate, .maskCommand], action: .windowMaximize),   // ⌥⌘↑
                ActionBinding(keyCode: 125, mods: [.maskAlternate, .maskCommand], action: .windowMinimize),    // ⌥⌘↓
                ActionBinding(keyCode: 123, mods: [.maskAlternate, .maskCommand], action: .windowLeftHalf),     // ⌥⌘←
                ActionBinding(keyCode: 124, mods: [.maskAlternate, .maskCommand], action: .windowRightHalf),    // ⌥⌘→
            ]
        case .showDesktop:
            return [ActionBinding(keyCode: 2, mods: [.maskCommand], action: .showDesktop)]                 // ⌘D
        case .screenshotClip:
            return [ActionBinding(keyCode: 1, mods: [.maskCommand, .maskShift], action: .screenshotToClipboard)]  // ⌘⇧S
        case .sleepMac:
            return [ActionBinding(keyCode: 37, mods: [.maskCommand], action: .sleepSystem)]                        // ⌘L
        case .sleepTimer:
            return [ActionBinding(keyCode: 37, mods: [.maskCommand, .maskShift], action: .sleepTimer)]            // ⌘⇧L
        default:
            return []
        }
    }

    // MARK: - Helpers

    private var none: UInt { 0 }
    private var cmd: UInt { NSEvent.ModifierFlags.command.rawValue }

    private func rule(_ fromKey: UInt16, _ fromMods: UInt,
                      _ toKey: UInt16, _ toMods: UInt,
                      onlyBundleID: String? = nil, skipEditing: Bool = false) -> RemapRule {
        RemapRule(from: KeyCombo(keyCode: fromKey, modifiers: fromMods),
                  to: KeyCombo(keyCode: toKey, modifiers: toMods),
                  onlyBundleID: onlyBundleID, skipWhenEditingText: skipEditing)
    }
}
