import AppKit
import CoreGraphics

/// Remapeia teclas em trânsito: para cada keyDown/keyUp, troca o keycode conforme a tabela.
/// Tap em thread dedicada (como os demais). É um transformador — nunca engole eventos.
final class KeyRemapper {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var tapThread: Thread?
    private var tapRunLoop: CFRunLoop?

    private static let modMask: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]

    private let lock = NSLock()
    private var rules: [RemapRule] = []
    private var actionBindings: [ActionBinding] = []
    private var frontmostBundleID = ""

    /// Atualiza as regras de rewrite (chamado da main thread quando os ajustes mudam).
    func setRules(_ newRules: [RemapRule]) {
        lock.lock()
        rules = newRules
        lock.unlock()
    }

    /// Atualiza os atalhos de ação (lançar app, snap de janela).
    func setActionBindings(_ bindings: [ActionBinding]) {
        lock.lock()
        actionBindings = bindings
        lock.unlock()
    }

    @discardableResult
    func start() -> Bool {
        guard eventTap == nil else { return true }

        // Rastreia o app em foco (para regras com escopo, ex.: Delete só no Finder).
        updateFrontmost()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.updateFrontmost() }

        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let remapper = Unmanaged<KeyRemapper>.fromOpaque(refcon).takeUnretainedValue()
                return remapper.handle(type: type, event: event)
            },
            userInfo: selfPtr
        ) else {
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)

        let thread = Thread { [weak self] in
            guard let self, let source = self.runLoopSource, let tap = self.eventTap else { return }
            self.tapRunLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            CFRunLoopRun()
        }
        thread.name = "com.bring.toolkit.remaptap"
        thread.qualityOfService = .userInteractive
        tapThread = thread
        thread.start()
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        // Suspenso enquanto o usuário grava/captura uma tecla nos Ajustes.
        if HotkeyGate.suspended { return Unmanaged.passUnretained(event) }

        let code = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let eventMods = event.flags.intersection(Self.modMask)

        lock.lock()
        let ruleSnapshot = rules
        let actionSnapshot = actionBindings
        let front = frontmostBundleID
        lock.unlock()

        // 1) Ações (lançar app, snap de janela): match EXATO de modificadores; engole a tecla.
        for binding in actionSnapshot where binding.keyCode == code && eventMods == binding.mods {
            if binding.excludeBundleIDs.contains(front) { continue }
            if type == .keyDown {
                let action = binding.action
                let key = binding.keyCode
                DispatchQueue.main.async { ActionRunner.run(action, triggerKey: key) }
            }
            return nil
        }

        // 2) Rewrite (remaps manuais + presets de simulação).
        for rule in ruleSnapshot where rule.from.keyCode == code {
            if let only = rule.onlyBundleID, only != front { continue }
            if rule.excludeBundleIDs.contains(front) { continue }

            let fromMods = rule.from.cgFlags
            // Casa se o evento CONTÉM os modificadores da regra; modificadores extras
            // (ex.: Shift para seleção) são preservados na saída.
            guard eventMods.contains(fromMods) else { continue }
            // Não dispara enquanto edita texto (ex.: renomeando um arquivo no Finder).
            if rule.skipWhenEditingText, AXFocus.isEditingText() { continue }

            let newMods = eventMods.subtracting(fromMods).union(rule.to.cgFlags)
            event.setIntegerValueField(.keyboardEventKeycode, value: Int64(rule.to.keyCode))
            event.flags = event.flags.subtracting(Self.modMask).union(newMods)
            return Unmanaged.passUnretained(event)
        }

        return Unmanaged.passUnretained(event)
    }

    private func updateFrontmost() {
        let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        lock.lock()
        frontmostBundleID = id
        lock.unlock()
    }
}
