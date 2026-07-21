import Foundation

/// Backup e restauração da configuração do Karabiner-Elements.
///
/// O `karabiner.json` guarda o perfil ativo COM as regras dos "complex modifications"
/// habilitados embutidas — então copiar esse arquivo preserva toda a config funcional.
/// O backup fica em Application Support (persiste entre rebuilds do app).
enum KarabinerBackup {
    static let configURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/karabiner/karabiner.json")

    static let backupURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/BringToolkit/karabiner-backup.json")

    /// Config padrão versionada dentro do toolkit (empacotada no .app pelo build.sh).
    /// Sobrevive à perda do Mac porque está no repositório/Git, não só no disco local.
    static var bundledDefaultURL: URL? {
        Bundle.main.url(forResource: "karabiner-default", withExtension: "json")
    }

    enum BackupError: LocalizedError {
        case noConfig
        case noBackup
        case noBundledDefault

        var errorDescription: String? {
            switch self {
            case .noConfig: return "Configuração do Karabiner não encontrada em ~/.config/karabiner/."
            case .noBackup: return "Nenhum backup salvo ainda."
            case .noBundledDefault: return "O toolkit não tem uma config padrão embutida."
            }
        }
    }

    static var configExists: Bool { FileManager.default.fileExists(atPath: configURL.path) }
    static var backupExists: Bool { FileManager.default.fileExists(atPath: backupURL.path) }
    static var hasBundledDefault: Bool { bundledDefaultURL != nil }

    static var backupDate: Date? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: backupURL.path) else { return nil }
        return attrs[.modificationDate] as? Date
    }

    /// Copia o karabiner.json atual para o backup (não altera a config viva).
    static func save() throws {
        guard configExists else { throw BackupError.noConfig }
        let dir = backupURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if backupExists { try FileManager.default.removeItem(at: backupURL) }
        try FileManager.default.copyItem(at: configURL, to: backupURL)
    }

    /// Escreve o backup por cima da config viva. O Karabiner recarrega sozinho o arquivo.
    static func restore() throws {
        guard backupExists else { throw BackupError.noBackup }
        try write(from: backupURL)
    }

    /// Escreve a config padrão do toolkit (versionada) por cima da config viva.
    static func applyBundledDefault() throws {
        guard let src = bundledDefaultURL else { throw BackupError.noBundledDefault }
        try write(from: src)
    }

    private static func write(from source: URL) throws {
        let dir = configURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if configExists { try FileManager.default.removeItem(at: configURL) }
        try FileManager.default.copyItem(at: source, to: configURL)
    }
}
