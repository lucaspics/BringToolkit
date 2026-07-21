import AppKit

/// Janela de Ajustes: personaliza atalhos dos módulos e o remapeamento de teclas.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var mainStack: NSStackView!

    private let loginItemSwitch = NSSwitch()
    private let switcherRecorder = ShortcutRecorderView()
    private let clipboardRecorder = ShortcutRecorderView()
    private let voiceFlowRecorder = ShortcutRecorderView()
    private let voiceFlowLLMSwitch = NSSwitch()

    // Remap
    private let fromCapture = KeyCaptureView()
    private let toCapture = KeyCaptureView()
    private let remapListStack = NSStackView()
    private var presetSwitches: [String: NSSwitch] = [:]
    private var presetExclusionButtons: [String: NSButton] = [:]
    private var exclusionsController: PresetExclusionsController?

    // Karabiner backup
    private let karabinerStatusLabel = NSTextField(labelWithString: "")
    private let karabinerRestoreButton = NSButton()

    private let rowWidth: CGFloat = 560

    func show() {
        if window == nil { buildWindow() }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: - Construção

    private func buildWindow() {
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 604, height: 400),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "Ajustes — BringToolkit"
        win.isReleasedWhenClosed = false
        win.delegate = self
        addTitlebarIcon(to: win)

        switcherRecorder.onChange = { combo in SettingsStore.shared.switcherCombo = combo }
        clipboardRecorder.onChange = { combo in SettingsStore.shared.clipboardCombo = combo }
        voiceFlowRecorder.onChange = { combo in SettingsStore.shared.voiceFlowCombo = combo }

        // Seção: Geral
        let geralTitle = label("Geral", font: .systemFont(ofSize: 15, weight: .bold))
        loginItemSwitch.target = self
        loginItemSwitch.action = #selector(toggleLoginItem)
        let loginRow = controlRow(title: "Iniciar junto com o macOS",
                                  subtitle: "Abre o BringToolkit automaticamente quando você liga o Mac.",
                                  control: loginItemSwitch)

        // Seção: Atalhos
        let atalhosTitle = label("Atalhos", font: .systemFont(ofSize: 15, weight: .bold))
        let atalhosSub = wrappedLabel("Clique num campo e tecle a combinação (precisa de ao menos um modificador).")
        let switcherRow = shortcutRow(title: "Alternar janelas",
                                      subtitle: "Segure o modificador e toque a tecla; solte para focar.",
                                      recorder: switcherRecorder)
        let clipboardRow = shortcutRow(title: "Histórico do Clipboard",
                                       subtitle: "Abre a lista dos últimos itens copiados.",
                                       recorder: clipboardRecorder)

        // Seção: Ditado por voz
        let voiceTitle = label("Ditado por voz", font: .systemFont(ofSize: 15, weight: .bold))
        let voiceRow = shortcutRow(title: "Push-to-talk",
                                   subtitle: "Segure para falar; solte para inserir o texto no app em foco.",
                                   recorder: voiceFlowRecorder)
        voiceFlowLLMSwitch.target = self
        voiceFlowLLMSwitch.action = #selector(toggleVoiceFlowLLM)
        let voiceLLMRow = controlRow(title: "Polir com LLM local",
                                     subtitle: "Usa o Ollama (localhost) para refinar o texto, se instalado. Sem ele, aplica a limpeza padrão por regras. Nada sai do seu Mac.",
                                     control: voiceFlowLLMSwitch)

        // Seção: Remapeamento
        // Seção: Estilo Windows (um toggle por preset)
        let presetTitle = label("Estilo Windows", font: .systemFont(ofSize: 15, weight: .bold))
        var presetRows: [NSView] = []
        for preset in WindowsPreset.allCases {
            let sw = NSSwitch()
            sw.target = self
            sw.action = #selector(togglePreset(_:))
            sw.identifier = NSUserInterfaceItemIdentifier(preset.rawValue)
            presetSwitches[preset.rawValue] = sw

            let exBtn = NSButton(title: "", target: self, action: #selector(openExclusions(_:)))
            exBtn.bezelStyle = .rounded
            exBtn.controlSize = .small
            exBtn.identifier = NSUserInterfaceItemIdentifier(preset.rawValue)
            exBtn.toolTip = "Apps onde este atalho não deve ser aplicado"
            presetExclusionButtons[preset.rawValue] = exBtn

            let controls = NSStackView(views: [exBtn, sw])
            controls.orientation = .horizontal
            controls.alignment = .centerY
            controls.spacing = 10
            presetRows.append(controlRow(title: preset.title, subtitle: preset.subtitle, control: controls))
        }

        // Seção: Remapeamento manual
        let remapTitle = label("Remapeamento manual", font: .systemFont(ofSize: 15, weight: .bold))
        let remapSub = wrappedLabel("Substitui uma tecla/acorde por outro. Ex.: J → K, ou ⌃C → ⌘C. (Não vale para CapsLock nem teclas modificadoras isoladas.)")

        remapListStack.orientation = .vertical
        remapListStack.alignment = .leading
        remapListStack.spacing = 6

        let addRow = buildAddRemapRow()

        // Seção: Karabiner (config padrão do toolkit + backup local)
        let karabinerTitle = label("Karabiner", font: .systemFont(ofSize: 15, weight: .bold))
        let karabinerSub = wrappedLabel("“Aplicar config do toolkit” grava a configuração padrão versionada no app — sobrevive à perda do Mac (está no repositório). O backup local é um extra. Ambos sobrescrevem a config atual; o Karabiner recarrega sozinho.")
        karabinerStatusLabel.font = .systemFont(ofSize: 11)
        karabinerStatusLabel.textColor = .secondaryLabelColor

        let kbApplyButton = NSButton(title: "Aplicar config do toolkit", target: self, action: #selector(applyToolkitKarabiner))
        kbApplyButton.bezelStyle = .rounded
        let kbSaveButton = NSButton(title: "Salvar backup", target: self, action: #selector(saveKarabiner))
        kbSaveButton.bezelStyle = .rounded
        karabinerRestoreButton.title = "Restaurar backup"
        karabinerRestoreButton.bezelStyle = .rounded
        karabinerRestoreButton.target = self
        karabinerRestoreButton.action = #selector(restoreKarabiner)
        let kbSpacer = NSView()
        kbSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let kbButtons = NSStackView(views: [kbApplyButton, kbSaveButton, karabinerRestoreButton, kbSpacer])
        kbButtons.orientation = .horizontal
        kbButtons.spacing = 10
        kbButtons.translatesAutoresizingMaskIntoConstraints = false
        kbButtons.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true

        let resetButton = NSButton(title: "Restaurar padrões", target: self, action: #selector(resetDefaults))
        resetButton.bezelStyle = .rounded

        var views: [NSView] = [geralTitle, loginRow, separator(),
                               atalhosTitle, atalhosSub, separator(),
                               switcherRow, clipboardRow, separator(),
                               voiceTitle, voiceRow, voiceLLMRow, separator(),
                               presetTitle]
        views.append(contentsOf: presetRows)
        views.append(separator())
        views.append(contentsOf: [remapTitle, remapSub, remapListStack, addRow, separator(),
                                  karabinerTitle, karabinerSub, karabinerStatusLabel, kbButtons, separator(),
                                  resetButton])
        mainStack = NSStackView(views: views)
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 12
        mainStack.edgeInsets = NSEdgeInsets(top: 20, left: 22, bottom: 20, right: 22)
        mainStack.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(mainStack)
        NSLayoutConstraint.activate([
            mainStack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            mainStack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            mainStack.topAnchor.constraint(equalTo: content.topAnchor),
            mainStack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        win.contentView = content
        window = win
    }

    private func buildAddRemapRow() -> NSView {
        fromCapture.placeholder = "Origem"
        toCapture.placeholder = "Destino"
        for cap in [fromCapture, toCapture] {
            cap.translatesAutoresizingMaskIntoConstraints = false
            cap.widthAnchor.constraint(equalToConstant: 120).isActive = true
            cap.heightAnchor.constraint(equalToConstant: 26).isActive = true
        }
        let arrow = label("→", font: .systemFont(ofSize: 14, weight: .semibold))
        let addBtn = NSButton(title: "Adicionar", target: self, action: #selector(addRemap))
        addBtn.bezelStyle = .rounded
        addBtn.controlSize = .small

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let h = NSStackView(views: [fromCapture, arrow, toCapture, spacer, addBtn])
        h.orientation = .horizontal
        h.alignment = .centerY
        h.spacing = 10
        h.translatesAutoresizingMaskIntoConstraints = false
        h.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true
        return h
    }

    // MARK: - Lista de remaps

    private func rebuildRemapList() {
        remapListStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let remaps = SettingsStore.shared.keyRemaps
        if remaps.isEmpty {
            let empty = label("Nenhum remapeamento configurado.",
                              font: .systemFont(ofSize: 12), color: .tertiaryLabelColor)
            remapListStack.addArrangedSubview(empty)
        } else {
            for remap in remaps {
                remapListStack.addArrangedSubview(remapRow(remap))
            }
        }
    }

    private func remapRow(_ remap: KeyRemap) -> NSView {
        let text = label("\(remap.fromName)   →   \(remap.toName)", font: .systemFont(ofSize: 13))
        let remove = NSButton(title: "Remover", target: self, action: #selector(removeRemap(_:)))
        remove.bezelStyle = .rounded
        remove.controlSize = .small
        remove.identifier = NSUserInterfaceItemIdentifier(remap.id)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let h = NSStackView(views: [text, spacer, remove])
        h.orientation = .horizontal
        h.alignment = .centerY
        h.spacing = 10
        h.translatesAutoresizingMaskIntoConstraints = false
        h.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true
        return h
    }

    // MARK: - Ações

    @objc private func addRemap() {
        guard let from = fromCapture.combo, let to = toCapture.combo else {
            NSSound.beep(); return
        }
        SettingsStore.shared.addRemap(from: from, to: to)
        fromCapture.combo = nil
        toCapture.combo = nil
        rebuildRemapList()
        resizeToFit()
    }

    @objc private func removeRemap(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        SettingsStore.shared.removeRemap(id: id)
        rebuildRemapList()
        resizeToFit()
    }

    @objc private func togglePreset(_ sender: NSSwitch) {
        guard let id = sender.identifier?.rawValue else { return }
        SettingsStore.shared.setPreset(id, enabled: sender.state == .on)
    }

    @objc private func openExclusions(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue,
              let preset = WindowsPreset(rawValue: id) else { return }
        let controller = PresetExclusionsController(presetID: id, presetTitle: preset.title)
        controller.onChange = { [weak self] in self?.updateExclusionButton(id) }
        exclusionsController = controller   // mantém vivo enquanto o popover está aberto
        controller.show(relativeTo: sender)
    }

    /// Atualiza o rótulo do botão de exceções com a contagem atual.
    private func updateExclusionButton(_ presetID: String) {
        guard let btn = presetExclusionButtons[presetID] else { return }
        let count = SettingsStore.shared.exclusions(for: presetID).count
        btn.title = count > 0 ? "Exceções (\(count))" : "Exceções"
    }

    @objc private func toggleVoiceFlowLLM() {
        SettingsStore.shared.voiceFlowLLMEnabled = voiceFlowLLMSwitch.state == .on
    }

    // MARK: - Karabiner backup

    @objc private func saveKarabiner() {
        do {
            try KarabinerBackup.save()
            refreshKarabinerStatus()
        } catch {
            presentError(error, context: "Não foi possível salvar o backup")
        }
    }

    @objc private func restoreKarabiner() {
        applyKarabiner(context: "Restaurar a configuração do Karabiner?",
                       detail: "Isso vai sobrescrever o seu karabiner.json atual pelo backup local salvo. O Karabiner recarrega automaticamente.",
                       failure: "Não foi possível restaurar") { try KarabinerBackup.restore() }
    }

    @objc private func applyToolkitKarabiner() {
        applyKarabiner(context: "Aplicar a config padrão do toolkit?",
                       detail: "Isso vai sobrescrever o seu karabiner.json atual pela configuração versionada no app. O Karabiner recarrega automaticamente.",
                       failure: "Não foi possível aplicar") { try KarabinerBackup.applyBundledDefault() }
    }

    private func applyKarabiner(context: String, detail: String, failure: String, action: () throws -> Void) {
        let alert = NSAlert()
        alert.messageText = context
        alert.informativeText = detail
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Aplicar")
        alert.addButton(withTitle: "Cancelar")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try action()
            let ok = NSAlert()
            ok.messageText = "Configuração aplicada"
            ok.informativeText = "O Karabiner deve recarregar em instantes."
            ok.runModal()
        } catch {
            presentError(error, context: failure)
        }
    }

    private func presentError(_ error: Error, context: String) {
        let alert = NSAlert()
        alert.messageText = context
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }

    private func refreshKarabinerStatus() {
        karabinerRestoreButton.isEnabled = KarabinerBackup.backupExists
        if let date = KarabinerBackup.backupDate {
            let f = DateFormatter()
            f.dateFormat = "dd/MM/yyyy 'às' HH:mm"
            karabinerStatusLabel.stringValue = "Último backup: \(f.string(from: date))"
        } else if !KarabinerBackup.configExists {
            karabinerStatusLabel.stringValue = "Karabiner não encontrado neste Mac."
        } else {
            karabinerStatusLabel.stringValue = "Nenhum backup salvo ainda."
        }
    }

    @objc private func toggleLoginItem() {
        LoginItemManager.setEnabled(loginItemSwitch.state == .on)
        // Reflete o estado real (caso o registro falhe ou precise de aprovação).
        loginItemSwitch.state = LoginItemManager.isEnabled ? .on : .off
    }

    @objc private func resetDefaults() {
        SettingsStore.shared.resetToDefaults()
        refresh()
    }

    private func refresh() {
        loginItemSwitch.state = LoginItemManager.isEnabled ? .on : .off
        switcherRecorder.combo = SettingsStore.shared.switcherCombo
        clipboardRecorder.combo = SettingsStore.shared.clipboardCombo
        voiceFlowRecorder.combo = SettingsStore.shared.voiceFlowCombo
        voiceFlowLLMSwitch.state = SettingsStore.shared.voiceFlowLLMEnabled ? .on : .off
        for (id, sw) in presetSwitches {
            sw.state = SettingsStore.shared.isPresetEnabled(id) ? .on : .off
        }
        for id in presetExclusionButtons.keys {
            updateExclusionButton(id)
        }
        refreshKarabinerStatus()
        fromCapture.combo = nil
        toCapture.combo = nil
        rebuildRemapList()
        resizeToFit()
    }

    private func resizeToFit() {
        guard let win = window, let content = win.contentView else { return }
        content.layoutSubtreeIfNeeded()
        win.setContentSize(mainStack.fittingSize)
    }

    // MARK: - Helpers

    private func shortcutRow(title: String, subtitle: String, recorder: ShortcutRecorderView) -> NSView {
        let name = label(title, font: .systemFont(ofSize: 13, weight: .semibold))
        let desc = label(subtitle, font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
        let texts = NSStackView(views: [name, desc])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 2

        recorder.translatesAutoresizingMaskIntoConstraints = false
        recorder.widthAnchor.constraint(equalToConstant: 190).isActive = true
        recorder.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let h = NSStackView(views: [texts, spacer, recorder])
        h.orientation = .horizontal
        h.alignment = .centerY
        h.spacing = 12
        h.translatesAutoresizingMaskIntoConstraints = false
        h.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true
        return h
    }

    /// Linha com título/descrição à esquerda e um controle (ex.: NSSwitch) à direita.
    private func controlRow(title: String, subtitle: String, control: NSView) -> NSView {
        let name = label(title, font: .systemFont(ofSize: 13, weight: .semibold))
        let desc = label(subtitle, font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
        desc.lineBreakMode = .byWordWrapping
        desc.usesSingleLineMode = false
        desc.preferredMaxLayoutWidth = rowWidth - 100

        let texts = NSStackView(views: [name, desc])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = 2

        control.setContentHuggingPriority(.required, for: .horizontal)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let h = NSStackView(views: [texts, spacer, control])
        h.orientation = .horizontal
        h.alignment = .centerY
        h.spacing = 12
        h.translatesAutoresizingMaskIntoConstraints = false
        h.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true
        return h
    }

    private func addTitlebarIcon(to win: NSWindow) {
        let icon = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
            .flatMap { NSImage(contentsOf: $0) } ?? NSApp.applicationIconImage

        let imageView = NSImageView(frame: NSRect(x: 10, y: 3, width: 18, height: 18))
        imageView.image = icon
        imageView.imageScaling = .scaleProportionallyUpOrDown

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 34, height: 22))
        container.addSubview(imageView)

        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = container
        accessory.layoutAttribute = .leading
        win.addTitlebarAccessoryViewController(accessory)
    }

    private func label(_ text: String, font: NSFont, color: NSColor = .labelColor) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = font
        field.textColor = color
        return field
    }

    private func wrappedLabel(_ text: String) -> NSTextField {
        let field = label(text, font: .systemFont(ofSize: 11), color: .secondaryLabelColor)
        field.lineBreakMode = .byWordWrapping
        field.usesSingleLineMode = false
        field.preferredMaxLayoutWidth = rowWidth
        return field
    }

    private func separator() -> NSView {
        let v = NSBox()
        v.boxType = .separator
        v.translatesAutoresizingMaskIntoConstraints = false
        v.widthAnchor.constraint(equalToConstant: rowWidth).isActive = true
        return v
    }
}
