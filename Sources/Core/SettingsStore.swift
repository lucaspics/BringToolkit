import Foundation

/// Preferências persistentes do toolkit (atalhos). Notifica quando muda.
final class SettingsStore {
    static let shared = SettingsStore()
    static let didChange = Notification.Name("BringToolkitSettingsDidChange")

    private let defaults = UserDefaults.standard
    private let switcherKey = "switcherCombo"
    private let clipboardKey = "clipboardCombo"
    private let remapsKey = "keyRemaps"
    private let presetsKey = "enabledPresets"

    var switcherCombo: KeyCombo {
        didSet { persist(switcherCombo, key: switcherKey); notify() }
    }
    var clipboardCombo: KeyCombo {
        didSet { persist(clipboardCombo, key: clipboardKey); notify() }
    }
    var keyRemaps: [KeyRemap] {
        didSet { persist(keyRemaps, key: remapsKey); notify() }
    }
    /// Ids (rawValue) dos presets "estilo Windows" ativos.
    var enabledPresets: Set<String> {
        didSet { defaults.set(Array(enabledPresets), forKey: presetsKey); notify() }
    }

    private init() {
        switcherCombo = Self.load(switcherKey, from: defaults) ?? .defaultSwitcher
        clipboardCombo = Self.load(clipboardKey, from: defaults) ?? .defaultClipboard
        keyRemaps = Self.loadArray(remapsKey, from: defaults) ?? []
        var presets = Set(defaults.stringArray(forKey: presetsKey) ?? [])
        // Migração do toggle antigo "windowsCopyPaste".
        if defaults.bool(forKey: "windowsCopyPaste") { presets.insert("editing") }
        enabledPresets = presets
    }

    func isPresetEnabled(_ id: String) -> Bool { enabledPresets.contains(id) }

    func setPreset(_ id: String, enabled: Bool) {
        if enabled { enabledPresets.insert(id) } else { enabledPresets.remove(id) }
    }

    func addRemap(from: KeyCombo, to: KeyCombo) {
        var list = keyRemaps.filter { $0.from != from }   // um destino por acorde de origem
        list.append(KeyRemap(from: from, to: to))
        keyRemaps = list
    }

    func removeRemap(id: String) {
        keyRemaps = keyRemaps.filter { $0.id != id }
    }

    func resetToDefaults() {
        switcherCombo = .defaultSwitcher
        clipboardCombo = .defaultClipboard
        keyRemaps = []
        enabledPresets = []
    }

    private func persist<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private func notify() {
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    private static func load(_ key: String, from defaults: UserDefaults) -> KeyCombo? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(KeyCombo.self, from: data)
    }

    private static func loadArray(_ key: String, from defaults: UserDefaults) -> [KeyRemap]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([KeyRemap].self, from: data)
    }
}

/// Portão global para suspender os atalhos enquanto o usuário grava um novo atalho
/// na janela de Ajustes (senão apertar ⌥Tab durante a gravação dispararia o switcher).
enum HotkeyGate {
    static var suspended = false
}
