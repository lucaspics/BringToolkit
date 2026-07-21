import Foundation

/// Limpeza do `~/Library/KeyBindings/DefaultKeyBinding.dict`.
///
/// Uma versão anterior gerava bindings de navegação (Home/End, Ctrl+seta) aqui, mas essa
/// abordagem quebrava apps Catalyst/Electron. O remapeamento de texto foi delegado ao
/// Karabiner-Elements. Este helper existe só para **remover** as chaves que aquela versão
/// possa ter deixado no arquivo, preservando qualquer binding do próprio usuário.
enum KeyBindingsManager {
    private static let fileURL: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/KeyBindings/DefaultKeyBinding.dict")

    private static let home  = "\u{F729}"
    private static let end   = "\u{F72B}"
    private static let left  = "\u{F702}"
    private static let right = "\u{F703}"

    /// Chaves que a versão antiga escrevia.
    private static let managedKeys: [String] = [
        home, "$" + home, end, "$" + end,
        "^" + left, "^" + right, "^$" + left, "^$" + right,
    ]

    /// Remove as chaves geridas por versões antigas. Idempotente.
    static func removeManagedBindings() {
        guard var dict = load(), managedKeys.contains(where: { dict[$0] != nil }) else { return }
        for key in managedKeys { dict.removeValue(forKey: key) }
        save(dict)
    }

    private static func load() -> [String: Any]? {
        guard let data = try? Data(contentsOf: fileURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = plist as? [String: Any] else {
            return nil
        }
        return dict
    }

    private static func save(_ dict: [String: Any]) {
        if dict.isEmpty {
            try? FileManager.default.removeItem(at: fileURL)
            return
        }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
        else { return }
        try? data.write(to: fileURL)
    }
}
