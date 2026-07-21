import Foundation

/// Um remapeamento: quando o acorde `from` é pressionado, o sistema recebe `to`.
/// Ambos são `KeyCombo` (tecla + modificadores opcionais), então cobre tanto
/// tecla-para-tecla (J → K) quanto acorde-para-acorde (⌘C → ⌃C).
struct KeyRemap: Codable, Equatable, Identifiable {
    var from: KeyCombo
    var to: KeyCombo

    var id: String { "\(from.modifiers)-\(from.keyCode)" }

    var fromName: String { from.displayString }
    var toName: String { to.displayString }
}

/// Regra efetiva aplicada pelo KeyRemapper (gerada em runtime a partir dos remaps manuais
/// e dos presets/toggles). Pode ser restrita a um app específico.
struct RemapRule {
    let from: KeyCombo
    let to: KeyCombo
    var onlyBundleID: String? = nil
    /// Se true, a regra é ignorada quando o foco está num campo de texto (ex.: renomear no Finder).
    var skipWhenEditingText: Bool = false
    /// Apps (bundle id) onde a regra NÃO deve valer (exceções por-app dos Ajustes).
    var excludeBundleIDs: Set<String> = []
}
