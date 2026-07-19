import AppKit
import CoreGraphics

/// Captura global de ⌥ (Option) + Tab usando um CGEventTap.
/// - Segurar ⌥ e tocar Tab → `onInvoke` (avança). Com Shift → `onReverse`.
/// - Soltar ⌥ → `onCommit` (confirma a seleção).
/// - Esc enquanto o switcher está visível → `onCancel`.
///
/// IMPORTANTE: o tap é `.defaultTap` (síncrono/bloqueante — precisa ser, para engolir o Tab).
/// Por isso ele roda numa **thread dedicada**, nunca na main, e a callback é mantida trivial:
/// ela apenas decide passar/engolir a tecla e devolve na hora, despachando o trabalho de UI
/// para a main thread de forma assíncrona. Assim, qualquer lentidão na main (montar o HUD,
/// chamadas de Accessibility, etc.) nunca congela o fluxo de teclado do sistema.
final class HotkeyManager {
    var onInvoke: (() -> Void)?
    var onReverse: (() -> Void)?
    var onCommit: (() -> Void)?
    var onCancel: (() -> Void)?
    var isActive: (() -> Bool)?

    /// Atalho configurável: segurar `requiredModifiers` e tocar `cycleKeyCode` avança;
    /// soltar os modificadores confirma. Padrão: ⌥ + Tab.
    var requiredModifiers: CGEventFlags = .maskAlternate
    var cycleKeyCode: Int64 = 48

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var tapThread: Thread?
    private var tapRunLoop: CFRunLoop?
    private var modifiersEngaged = false   // acessado só na thread do tap

    private let kEscape: Int64 = 53

    @discardableResult
    func start() -> Bool {
        guard eventTap == nil else { return true }

        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                return manager.handle(type: type, event: event)
            },
            userInfo: selfPtr
        ) else {
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)

        // Serve o tap num run loop próprio, isolado da main thread.
        let thread = Thread { [weak self] in
            guard let self, let source = self.runLoopSource, let tap = self.eventTap else { return }
            self.tapRunLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            CFRunLoopRun()
        }
        thread.name = "com.bring.toolkit.eventtap"
        thread.qualityOfService = .userInteractive
        tapThread = thread
        thread.start()
        return true
    }

    func stop() {
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let runLoop = tapRunLoop { CFRunLoopStop(runLoop) }
        eventTap = nil
        runLoopSource = nil
        tapThread = nil
        tapRunLoop = nil
    }

    /// Roda na thread do tap. Mantém-se mínima: decide passar/engolir e devolve na hora.
    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // O sistema pode desabilitar o tap; reabilita.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        // Suspenso enquanto o usuário grava um atalho na janela de Ajustes.
        if HotkeyGate.suspended { return Unmanaged.passUnretained(event) }

        let flags = event.flags
        let mods = requiredModifiers
        let modsActive = flags.contains(mods)

        if type == .flagsChanged {
            if modsActive {
                modifiersEngaged = true
            } else if modifiersEngaged {
                modifiersEngaged = false
                dispatch { $0.onCommit?() }
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .keyDown {
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

            if modsActive && keyCode == cycleKeyCode {
                // Ignora auto-repeat para não disparar avanço em cascata.
                if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
                    return nil
                }
                // Shift inverte o sentido — a menos que Shift já faça parte do próprio atalho.
                let shiftIsModifier = mods.contains(.maskShift)
                let reverse = !shiftIsModifier && flags.contains(.maskShift)
                dispatch { reverse ? $0.onReverse?() : $0.onInvoke?() }
                return nil // engole a tecla para não digitá-la
            }

            if keyCode == kEscape, isActive?() == true {
                dispatch { $0.onCancel?() }
                return nil
            }
        }

        return Unmanaged.passUnretained(event)
    }

    /// Executa o trabalho de UI na main thread, fora do caminho síncrono do HID.
    private func dispatch(_ work: @escaping (HotkeyManager) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            work(self)
        }
    }
}
