import AppKit
import ApplicationServices
import CoreGraphics

/// Lista as janelas do Space atual e ativa/levanta a janela escolhida via Accessibility API.
enum WindowEnumerator {

    /// Janelas visíveis no Space atual, ordenadas do topo (frente) para o fundo.
    static func currentWindows() -> [WindowInfo] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        let runningApps = NSWorkspace.shared.runningApplications
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var result: [WindowInfo] = []

        for dict in raw {
            guard let layer = dict[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let windowID = dict[kCGWindowNumber as String] as? CGWindowID else { continue }
            guard let pid = dict[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID else { continue }

            guard
                let boundsDict = dict[kCGWindowBounds as String] as? [String: Any],
                let frame = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
            else { continue }

            // Descarta overlays/barras minúsculas.
            if frame.width < 60 || frame.height < 60 { continue }

            let ownerName = dict[kCGWindowOwnerName as String] as? String ?? ""
            let title = dict[kCGWindowName as String] as? String ?? ""
            let displayTitle = title.isEmpty ? ownerName : title

            let app = runningApps.first { $0.processIdentifier == pid }

            result.append(WindowInfo(
                windowID: windowID,
                pid: pid,
                appName: ownerName,
                title: displayTitle,
                frame: frame,
                appIcon: app?.icon,
                thumbnail: nil
            ))
        }

        return result
    }

    /// Traz a janela para a frente e dá foco a ela.
    static func activate(_ window: WindowInfo) {
        NSRunningApplication(processIdentifier: window.pid)?.activate()

        let appElement = AXUIElementCreateApplication(window.pid)
        // Limita qualquer chamada AX a 0,5s: um app-alvo lento não pode travar a main thread
        // (o timeout padrão do AX é de vários segundos).
        AXUIElementSetMessagingTimeout(appElement, 0.5)

        var windowsRef: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
            let axWindows = windowsRef as? [AXUIElement]
        else { return }

        // Casa a janela do CGWindowList com a AXUIElement pela proximidade de posição/tamanho.
        var best: AXUIElement?
        var bestScore = CGFloat.greatestFiniteMagnitude
        for ax in axWindows {
            guard let f = axFrame(of: ax) else { continue }
            let score = abs(f.origin.x - window.frame.origin.x)
                + abs(f.origin.y - window.frame.origin.y)
                + abs(f.width - window.frame.width)
                + abs(f.height - window.frame.height)
            if score < bestScore { bestScore = score; best = ax }
        }

        guard let target = best else { return }
        AXUIElementPerformAction(target, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(target, kAXMainAttribute as CFString, kCFBooleanTrue)
    }

    private static func axFrame(of element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
            AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success
        else { return nil }

        var point = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posRef as! AXValue, .cgPoint, &point)
        AXValueGetValue(sizeRef as! AXValue, .cgSize, &size)
        return CGRect(origin: point, size: size)
    }
}
