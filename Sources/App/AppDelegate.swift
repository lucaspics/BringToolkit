import AppKit

/// Bootstrap do BringToolkit: item de menubar, permissões compartilhadas e
/// registro/inicialização dos módulos (features).
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var features: [Feature] = []
    private let settingsController = SettingsWindowController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()

        // Permissões usadas pelos módulos (Acessibilidade + Gravação de Tela +
        // Microfone/Fala para o ditado por voz).
        PermissionsManager.ensureAccessibility(prompt: true)
        PermissionsManager.ensureScreenRecording()
        PermissionsManager.ensureMicrophone()
        PermissionsManager.ensureSpeechRecognition()

        // Módulos ativos do toolkit. Novos recursos entram aqui.
        features = [
            WindowSwitcherFeature(),
            ClipboardHistoryFeature(),
            KeyRemapFeature(),
            VoiceFlowFeature(),
        ]
        features.forEach { $0.start() }
        NSLog("[BringToolkit] \(features.count) módulo(s) iniciado(s).")
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            if let url = Bundle.main.url(forResource: "menubar", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                // Ocupa quase toda a altura da barra de menus (menos ~2pt de respiro).
                let side = max(18, NSStatusBar.system.thickness - 2)
                image.size = NSSize(width: side, height: side)
                image.isTemplate = false   // mantém as cores do logo
                button.image = image
            } else {
                button.image = NSImage(systemSymbolName: "square.grid.2x2",
                                       accessibilityDescription: "Bring Toolkit")
            }
        }
        let menu = NSMenu()
        menu.font = NSFont.menuFont(ofSize: 15)   // um pouco maior, no estilo do menu de Wi-Fi

        let header = NSMenuItem(title: "BringToolkit", action: nil, keyEquivalent: "")
        header.isEnabled = false
        header.attributedTitle = NSAttributedString(
            string: "BringToolkit",
            attributes: [.font: NSFont.boldSystemFont(ofSize: 15)]
        )
        menu.addItem(header)

        menu.addItem(.separator())
        addItem(to: menu, title: "Ajustes…", action: #selector(openSettings), key: ",")

        menu.addItem(.separator())
        menu.addItem(sectionHeaderItem("Permissões"))
        addItem(to: menu, title: "Abrir Acessibilidade…", action: #selector(openAX))
        addItem(to: menu, title: "Abrir Gravação de Tela…", action: #selector(openSC))
        addItem(to: menu, title: "Abrir Microfone…", action: #selector(openMic))

        menu.addItem(.separator())
        addItem(to: menu, title: "Sair", action: #selector(quit), key: "q")

        statusItem.menu = menu
    }

    private func addItem(to menu: NSMenu, title: String, action: Selector, key: String = "") {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
    }

    /// Cabeçalho de seção com fonte um pouco maior (o sectionHeader nativo é fixo e pequeno).
    private func sectionHeaderItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        item.attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        )
        return item
    }

    @objc private func openSettings() { settingsController.show() }
    @objc private func openAX() { PermissionsManager.openAccessibilitySettings() }
    @objc private func openSC() { PermissionsManager.openScreenRecordingSettings() }
    @objc private func openMic() { PermissionsManager.openMicrophoneSettings() }
    @objc private func quit() { NSApp.terminate(nil) }
}
