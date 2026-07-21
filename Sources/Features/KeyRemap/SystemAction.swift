import AppKit
import ApplicationServices

/// Ação de sistema disparada por um atalho (diferente de um remap de tecla).
enum SystemAction {
    case activityMonitor
    case openFinder
    case openLaunchpad
    case windowMinimize
    case windowMaximize
    case windowLeftHalf
    case windowRightHalf
    case showDesktop
    case screenshotToClipboard
}

/// Vínculo atalho (exato) → ação.
struct ActionBinding {
    let keyCode: UInt16
    let mods: CGEventFlags
    let action: SystemAction
    /// Apps (bundle id) onde a ação não deve disparar.
    var excludeBundleIDs: Set<String> = []
}

/// Executa a ação (sempre na main thread). Apps são abertos por **lançamento interno**
/// (bundle id via NSWorkspace), nunca simulando teclas.
enum ActionRunner {
    static func run(_ action: SystemAction) {
        switch action {
        case .activityMonitor: launch(bundleID: "com.apple.ActivityMonitor")
        case .openLaunchpad:   launch(bundleID: "com.apple.launchpad.launcher")
        case .openFinder:      launch(bundleID: "com.apple.finder")
        case .windowMinimize:  WindowManager.minimize()
        case .windowMaximize:  WindowManager.snap(.maximize)
        case .windowLeftHalf:  WindowManager.snap(.leftHalf)
        case .windowRightHalf: WindowManager.snap(.rightHalf)
        case .showDesktop:     ShowDesktop.toggle()
        case .screenshotToClipboard: screenshotSelectionToClipboard()
        }
    }

    /// Captura interativa de uma área da tela direto para o clipboard, usando a ferramenta
    /// interna do macOS (`screencapture -i -c`) — sem simular teclas.
    private static func screenshotSelectionToClipboard() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-i", "-c"]   // -i: seleção interativa · -c: para o clipboard
        try? task.run()
    }

    private static func launch(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

/// Exibe/oculta a Mesa (Show Desktop) via a notificação interna do Dock — sem simular
/// teclas. `CoreDockSendNotification` vive no Carbon.framework (SPI), carregado sob demanda.
enum ShowDesktop {
    private typealias Fn = @convention(c) (CFString, Int32) -> Void
    private static let sendNotification: Fn? = {
        guard let handle = dlopen("/System/Library/Frameworks/Carbon.framework/Carbon", RTLD_NOW),
              let sym = dlsym(handle, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(sym, to: Fn.self)
    }()

    static func toggle() {
        sendNotification?("com.apple.showdesktop.awake" as CFString, 0)
    }
}

/// Posiciona/minimiza a janela em foco via Accessibility.
enum WindowManager {
    enum Snap { case maximize, leftHalf, rightHalf }

    static func minimize() {
        guard let window = focusedWindow() else { return }
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
    }

    static func snap(_ kind: Snap) {
        // 1) Tenta o tiling NATIVO do macOS (menu Window ▸ Move & Resize) — animação nativa.
        if NativeTiling.perform(kind) { return }

        // 2) Fallback: posiciona direto via AX (sem animação) se o menu nativo não existir.
        guard let window = focusedWindow(), let screen = NSScreen.main else { return }
        let vf = screen.visibleFrame
        let target: NSRect
        switch kind {
        case .maximize:  target = vf
        case .leftHalf:  target = NSRect(x: vf.minX, y: vf.minY, width: vf.width / 2, height: vf.height)
        case .rightHalf: target = NSRect(x: vf.midX, y: vf.minY, width: vf.width / 2, height: vf.height)
        }
        let ax = nsToAX(target)
        setValue(window, kAXPositionAttribute, ax.origin)
        setValue(window, kAXSizeAttribute, ax.size)
        setValue(window, kAXPositionAttribute, ax.origin)
    }

    // MARK: - Helpers

    private static func focusedWindow() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var windowRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &windowRef) == .success,
              let window = windowRef, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        return (window as! AXUIElement)
    }

    /// Converte um NSRect (origem inferior-esquerda) para coords AX (origem superior-esquerda).
    private static func nsToAX(_ r: NSRect) -> CGRect {
        let primaryHeight = (NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.main)?.frame.height ?? 0
        return CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    private static func setValue(_ window: AXUIElement, _ attr: String, _ point: CGPoint) {
        var p = point
        if let value = AXValueCreate(.cgPoint, &p) {
            AXUIElementSetAttributeValue(window, attr as CFString, value)
        }
    }

    private static func setValue(_ window: AXUIElement, _ attr: String, _ size: CGSize) {
        var s = size
        if let value = AXValueCreate(.cgSize, &s) {
            AXUIElementSetAttributeValue(window, attr as CFString, value)
        }
    }
}

/// Dispara o tiling NATIVO do macOS acionando o item de menu correspondente do app em
/// foco (Window ▸ Move & Resize ▸ …). Assim a animação é feita pelo WindowServer — igual
/// ao Halves nativo — em vez de movermos a janela por AX. Retorna `true` se acionou.
enum NativeTiling {
    static func perform(_ kind: WindowManager.Snap) -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)

        var menuBarRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXMenuBarAttribute as CFString, &menuBarRef) == .success,
              let menuBar = menuBarRef, CFGetTypeID(menuBar) == AXUIElementGetTypeID() else {
            VFLog.log("TILING: sem menu bar em \(app.localizedName ?? "?")")
            return false
        }

        // Acha o menu "Window" (ou "Janela").
        guard let windowMenu = children(menuBar as! AXUIElement).first(where: {
            windowMenuTitles.contains(title($0).lowercased())
        }) else {
            VFLog.log("TILING: menu Window não encontrado em \(app.localizedName ?? "?")")
            return false
        }

        // Busca recursiva do item alvo, registrando os títulos para diagnóstico.
        var tree: [String] = []
        let targets = candidateTitles(for: kind)
        if let item = search(windowMenu, matching: targets, depth: 0, tree: &tree) {
            let ok = AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
            VFLog.log("TILING: item alvo acionado=\(ok) (\(kind))")
            return ok
        }

        VFLog.log("TILING: alvo \(kind) não achado. Itens do menu Window:\n" + tree.joined(separator: "\n"))
        return false
    }

    // Títulos candidatos (minúsculos) — cobrem inglês e português, versões recentes.
    private static let windowMenuTitles: Set<String> = ["window", "janela"]

    private static func candidateTitles(for kind: WindowManager.Snap) -> Set<String> {
        switch kind {
        case .leftHalf:
            return ["left", "left half", "tile window to left of screen",
                    "move window to left side of screen", "esquerda", "metade esquerda"]
        case .rightHalf:
            return ["right", "right half", "tile window to right of screen",
                    "move window to right side of screen", "direita", "metade direita"]
        case .maximize:
            return ["fill", "preencher", "zoom", "maximizar"]
        }
    }

    // MARK: - AX helpers

    private static func children(_ el: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &ref) == .success,
              let arr = ref as? [AXUIElement] else { return [] }
        return arr
    }

    private static func title(_ el: AXUIElement) -> String {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXTitleAttribute as CFString, &ref) == .success,
              let s = ref as? String else { return "" }
        return s.trimmingCharacters(in: .whitespaces)
    }

    private static func search(_ el: AXUIElement, matching targets: Set<String>,
                               depth: Int, tree: inout [String]) -> AXUIElement? {
        guard depth <= 5 else { return nil }
        for child in children(el) {
            let t = title(child)
            if !t.isEmpty { tree.append(String(repeating: "  ", count: depth) + t) }
            if targets.contains(t.lowercased()) { return child }
            if let found = search(child, matching: targets, depth: depth + 1, tree: &tree) {
                return found
            }
        }
        return nil
    }
}

/// Detecta se o foco está num campo de texto editável (para não excluir arquivo durante rename).
enum AXFocus {
    static func isEditingText() -> Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.2)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focused = focusedRef, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let element = focused as! AXUIElement

        var roleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef) == .success,
              let role = roleRef as? String else { return false }
        return role == (kAXTextFieldRole as String) || role == (kAXTextAreaRole as String)
    }
}
