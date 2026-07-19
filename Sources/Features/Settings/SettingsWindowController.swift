import AppKit

/// Janela de Ajustes: personaliza atalhos dos módulos e o remapeamento de teclas.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var mainStack: NSStackView!

    private let switcherRecorder = ShortcutRecorderView()
    private let clipboardRecorder = ShortcutRecorderView()

    // Remap
    private let fromCapture = KeyCaptureView()
    private let toCapture = KeyCaptureView()
    private let remapListStack = NSStackView()
    private var presetSwitches: [String: NSSwitch] = [:]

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

        // Seção: Atalhos
        let atalhosTitle = label("Atalhos", font: .systemFont(ofSize: 15, weight: .bold))
        let atalhosSub = wrappedLabel("Clique num campo e tecle a combinação (precisa de ao menos um modificador).")
        let switcherRow = shortcutRow(title: "Alternar janelas",
                                      subtitle: "Segure o modificador e toque a tecla; solte para focar.",
                                      recorder: switcherRecorder)
        let clipboardRow = shortcutRow(title: "Histórico do Clipboard",
                                       subtitle: "Abre a lista dos últimos itens copiados.",
                                       recorder: clipboardRecorder)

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
            presetRows.append(controlRow(title: preset.title, subtitle: preset.subtitle, control: sw))
        }

        // Seção: Remapeamento manual
        let remapTitle = label("Remapeamento manual", font: .systemFont(ofSize: 15, weight: .bold))
        let remapSub = wrappedLabel("Substitui uma tecla/acorde por outro. Ex.: J → K, ou ⌃C → ⌘C. (Não vale para CapsLock nem teclas modificadoras isoladas.)")

        remapListStack.orientation = .vertical
        remapListStack.alignment = .leading
        remapListStack.spacing = 6

        let addRow = buildAddRemapRow()

        let resetButton = NSButton(title: "Restaurar padrões", target: self, action: #selector(resetDefaults))
        resetButton.bezelStyle = .rounded

        var views: [NSView] = [atalhosTitle, atalhosSub, separator(),
                               switcherRow, clipboardRow, separator(),
                               presetTitle]
        views.append(contentsOf: presetRows)
        views.append(separator())
        views.append(contentsOf: [remapTitle, remapSub, remapListStack, addRow, separator(), resetButton])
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

    @objc private func resetDefaults() {
        SettingsStore.shared.resetToDefaults()
        refresh()
    }

    private func refresh() {
        switcherRecorder.combo = SettingsStore.shared.switcherCombo
        clipboardRecorder.combo = SettingsStore.shared.clipboardCombo
        for (id, sw) in presetSwitches {
            sw.state = SettingsStore.shared.isPresetEnabled(id) ? .on : .off
        }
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
