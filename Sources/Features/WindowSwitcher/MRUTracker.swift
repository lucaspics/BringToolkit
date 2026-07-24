import AppKit
import ApplicationServices
import CoreGraphics

/// Mantém a ordem "usadas mais recentemente" (MRU) das janelas, estilo Alt+Tab do Windows:
/// a janela em foco vai para a frente da lista, a anterior fica em segundo, e assim por diante.
///
/// A z-order crua do `CGWindowList` só reflete o empilhamento atual; ela não guarda o histórico
/// de foco entre apps nem entre janelas do mesmo app. Este rastreador escuta as trocas de foco e
/// promove a janela correspondente, de modo que a lista do switcher fique estável e previsível.
final class MRUTracker {
    static let shared = MRUTracker()

    /// IDs de janela em ordem MRU (frente = mais recente).
    private var order: [CGWindowID] = []
    /// Um observer de Acessibilidade por app, para captar trocas de janela dentro do mesmo app.
    private var observers: [pid_t: AXObserver] = [:]
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private var started = false

    private init() {}

    // MARK: - Ciclo de vida

    /// Começa a observar ativações de app e semeia a ordem com a z-order atual.
    func start() {
        guard !started else { return }
        started = true

        // Semeia com a z-order atual (frente primeiro), para o primeiro ⌥Tab já fazer sentido.
        order = WindowEnumerator.currentWindows().map { $0.windowID }

        let wc = NSWorkspace.shared.notificationCenter
        wc.addObserver(
            self, selector: #selector(appActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
        wc.addObserver(
            self, selector: #selector(appTerminated(_:)),
            name: NSWorkspace.didTerminateApplicationNotification, object: nil
        )

        // Instala observers para os apps já em execução.
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            installObserver(for: app.processIdentifier)
        }
    }

    // MARK: - API pública

    /// Move uma janela para a frente da ordem MRU (chamado quando o switcher confirma uma troca).
    func promote(_ id: CGWindowID) {
        guard id != kCGNullWindowID else { return }
        order.removeAll { $0 == id }
        order.insert(id, at: 0)
    }

    /// Reordena as janelas dadas segundo a MRU: conhecidas primeiro (na ordem MRU), o resto
    /// depois preservando a z-order de entrada. Também poda IDs que já não existem.
    func ordered(_ windows: [WindowInfo]) -> [WindowInfo] {
        let present = Set(windows.map { $0.windowID })
        order.removeAll { !present.contains($0) }

        var rank: [CGWindowID: Int] = [:]
        for (i, id) in order.enumerated() { rank[id] = i }
        let unknownBase = order.count

        return windows.enumerated().sorted { a, b in
            let ra = rank[a.element.windowID] ?? (unknownBase + a.offset)
            let rb = rank[b.element.windowID] ?? (unknownBase + b.offset)
            return ra < rb
        }.map { $0.element }
    }

    // MARK: - Observação de foco

    @objc private func appActivated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        let pid = app.processIdentifier
        installObserver(for: pid)
        promoteFrontWindow(of: pid)
    }

    @objc private func appTerminated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        removeObserver(for: app.processIdentifier)
    }

    /// Promove a janela mais à frente (topo da z-order) pertencente ao app dado.
    /// Cobre tanto a troca entre apps quanto o clique em outra janela do mesmo app.
    fileprivate func promoteFrontWindow(of pid: pid_t) {
        guard pid != ownPID, let id = frontWindowID(of: pid) else { return }
        promote(id)
    }

    private func frontWindowID(of pid: pid_t) -> CGWindowID? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        for dict in raw {
            guard
                let layer = dict[kCGWindowLayer as String] as? Int, layer == 0,
                let owner = dict[kCGWindowOwnerPID as String] as? pid_t, owner == pid,
                let windowID = dict[kCGWindowNumber as String] as? CGWindowID,
                let boundsDict = dict[kCGWindowBounds as String] as? [String: Any],
                let frame = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                frame.width >= 60, frame.height >= 60
            else { continue }
            return windowID   // primeira coincidência = topo da z-order desse app
        }
        return nil
    }

    // MARK: - Observers de Acessibilidade

    private func installObserver(for pid: pid_t) {
        guard pid != ownPID, observers[pid] == nil else { return }

        var observer: AXObserver?
        let callback: AXObserverCallback = { _, element, _, refcon in
            guard let refcon else { return }
            let tracker = Unmanaged<MRUTracker>.fromOpaque(refcon).takeUnretainedValue()
            var elementPID: pid_t = 0
            AXUIElementGetPid(element, &elementPID)
            // Já roda na main run loop (fonte adicionada abaixo).
            tracker.promoteFrontWindow(of: elementPID)
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return }

        let appElement = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(observer, appElement, kAXFocusedWindowChangedNotification as CFString, refcon)
        AXObserverAddNotification(observer, appElement, kAXMainWindowChangedNotification as CFString, refcon)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)

        observers[pid] = observer
    }

    private func removeObserver(for pid: pid_t) {
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
    }
}
