import AppKit

/// Metadados de um app a partir do bundle id (nome + ícone), para exibir na UI.
enum AppInfo {
    static func url(for bundleID: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    static func name(for bundleID: String) -> String {
        guard let url = url(for: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path)
            .replacingOccurrences(of: ".app", with: "")
    }

    static func icon(for bundleID: String) -> NSImage {
        if let url = url(for: bundleID) {
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 18, height: 18)
            return icon
        }
        let fallback = NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil) ?? NSImage()
        fallback.size = NSSize(width: 18, height: 18)
        return fallback
    }
}

/// Popover que edita a lista de apps excluídos de um preset. Persiste direto no
/// SettingsStore e avisa via `onChange` (para a linha atualizar a contagem).
final class PresetExclusionsController: NSViewController {
    private let presetID: String
    private let presetTitle: String
    var onChange: (() -> Void)?

    private let listStack = NSStackView()
    private let popover = NSPopover()
    private static let width: CGFloat = 340

    init(presetID: String, presetTitle: String) {
        self.presetID = presetID
        self.presetTitle = presetTitle
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) não implementado") }

    override func loadView() {
        let title = NSTextField(labelWithString: "Não aplicar “\(presetTitle)” em:")
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        title.preferredMaxLayoutWidth = Self.width - 28

        listStack.orientation = .vertical
        listStack.alignment = .leading
        listStack.spacing = 6

        let openBtn = NSButton(title: "Apps abertos…", target: self, action: #selector(pickRunning(_:)))
        let browseBtn = NSButton(title: "Procurar…", target: self, action: #selector(browse))
        for b in [openBtn, browseBtn] { b.bezelStyle = .rounded; b.controlSize = .small }
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let buttons = NSStackView(views: [openBtn, browseBtn, spacer])
        buttons.orientation = .horizontal
        buttons.spacing = 8

        let root = NSStackView(views: [title, separator(), listStack, separator(), buttons])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 10
        root.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        root.translatesAutoresizingMaskIntoConstraints = false
        root.setHuggingPriority(.required, for: .horizontal)

        let container = NSView()
        container.addSubview(root)
        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: Self.width),
            root.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            root.topAnchor.constraint(equalTo: container.topAnchor),
            root.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        view = container
    }

    func show(relativeTo view: NSView) {
        popover.behavior = .transient
        popover.contentViewController = self
        rebuildList()
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: .maxY)
    }

    // MARK: - Lista

    private func rebuildList() {
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let apps = SettingsStore.shared.exclusions(for: presetID)
        if apps.isEmpty {
            let empty = NSTextField(labelWithString: "Nenhuma exceção — o preset vale em todos os apps.")
            empty.font = .systemFont(ofSize: 11)
            empty.textColor = .tertiaryLabelColor
            listStack.addArrangedSubview(empty)
            return
        }
        for bundleID in apps {
            listStack.addArrangedSubview(row(for: bundleID))
        }
        popover.contentSize = view.fittingSize
    }

    private func row(for bundleID: String) -> NSView {
        let icon = NSImageView(image: AppInfo.icon(for: bundleID))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 18).isActive = true

        let name = NSTextField(labelWithString: AppInfo.name(for: bundleID))
        name.font = .systemFont(ofSize: 12)
        name.lineBreakMode = .byTruncatingTail

        let remove = NSButton(title: "Remover", target: self, action: #selector(removeApp(_:)))
        remove.bezelStyle = .rounded
        remove.controlSize = .small
        remove.identifier = NSUserInterfaceItemIdentifier(bundleID)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let h = NSStackView(views: [icon, name, spacer, remove])
        h.orientation = .horizontal
        h.alignment = .centerY
        h.spacing = 8
        h.translatesAutoresizingMaskIntoConstraints = false
        h.widthAnchor.constraint(equalToConstant: Self.width - 28).isActive = true
        return h
    }

    // MARK: - Ações

    @objc private func removeApp(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        SettingsStore.shared.removeExclusion(id, from: presetID)
        rebuildList()
        onChange?()
    }

    @objc private func browse() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Excluir"
        if panel.runModal() == .OK, let url = panel.url,
           let id = Bundle(url: url)?.bundleIdentifier {
            add(id)
        }
    }

    @objc private func pickRunning(_ sender: NSButton) {
        let already = Set(SettingsStore.shared.exclusions(for: presetID))
        let menu = NSMenu()
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .filter { $0.bundleIdentifier != nil && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .filter { !already.contains($0.bundleIdentifier!) }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }

        if apps.isEmpty {
            let item = NSMenuItem(title: "Nenhum app disponível", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        for app in apps {
            let item = NSMenuItem(title: app.localizedName ?? app.bundleIdentifier!,
                                  action: #selector(addFromMenu(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = app.bundleIdentifier
            if let icon = app.icon { icon.size = NSSize(width: 16, height: 16); item.image = icon }
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }

    @objc private func addFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        add(id)
    }

    private func add(_ bundleID: String) {
        SettingsStore.shared.addExclusion(bundleID, to: presetID)
        rebuildList()
        onChange?()
    }

    private func separator() -> NSView {
        let v = NSBox()
        v.boxType = .separator
        v.translatesAutoresizingMaskIntoConstraints = false
        v.widthAnchor.constraint(equalToConstant: Self.width - 28).isActive = true
        return v
    }
}
