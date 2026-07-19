import AppKit
import ApplicationServices

/// Ação de sistema disparada por um atalho (diferente de um remap de tecla).
enum SystemAction {
    case activityMonitor
    case openFinder
    case openTerminal
    case windowMinimize
    case windowMaximize
    case windowLeftHalf
    case windowRightHalf
}

/// Vínculo atalho (exato) → ação.
struct ActionBinding {
    let keyCode: UInt16
    let mods: CGEventFlags
    let action: SystemAction
}

/// Executa a ação (sempre na main thread).
enum ActionRunner {
    static func run(_ action: SystemAction) {
        switch action {
        case .activityMonitor: launch(bundleID: "com.apple.ActivityMonitor")
        case .openTerminal:    launch(bundleID: "com.apple.Terminal")
        case .openFinder:      NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser)
        case .windowMinimize:  WindowManager.minimize()
        case .windowMaximize:  WindowManager.snap(.maximize)
        case .windowLeftHalf:  WindowManager.snap(.leftHalf)
        case .windowRightHalf: WindowManager.snap(.rightHalf)
        }
    }

    private static func launch(bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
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
        guard let window = focusedWindow(),
              let screen = NSScreen.main else { return }
        let vf = screen.visibleFrame   // bottom-left, coords globais NS

        let target: NSRect
        switch kind {
        case .maximize:  target = vf
        case .leftHalf:  target = NSRect(x: vf.minX, y: vf.minY, width: vf.width / 2, height: vf.height)
        case .rightHalf: target = NSRect(x: vf.midX, y: vf.minY, width: vf.width / 2, height: vf.height)
        }

        let ax = nsToAX(target)
        setValue(window, kAXPositionAttribute, ax.origin)   // posição antes do tamanho
        setValue(window, kAXSizeAttribute, ax.size)
        setValue(window, kAXPositionAttribute, ax.origin)   // reafirma (alguns apps ajustam)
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
