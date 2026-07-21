import AppKit
import CoreGraphics

/// Captura global do chord push-to-talk (padrão: segurar ⌥Space) usando um CGEventTap.
/// - keyDown do trigger com os modificadores ativos → `onStart` (começa a gravar).
/// - keyUp do trigger, ou soltar os modificadores → `onStop` (transcreve e insere).
///
/// Mesmo padrão dos outros managers: tap `.defaultTap` (precisa engolir o Space para
/// não digitá-lo) rodando numa thread dedicada, callback trivial, trabalho na main.
final class PushToTalkHotkeyManager {
    var onStart: (() -> Void)?
    var onStop: (() -> Void)?

    /// Chord configurável: segurar `requiredModifiers` + `triggerKeyCode`. Padrão: ⌥Space.
    var requiredModifiers: CGEventFlags = .maskAlternate
    var triggerKeyCode: Int64 = 49

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var tapThread: Thread?
    private var tapRunLoop: CFRunLoop?
    private var held = false   // acessado só na thread do tap

    @discardableResult
    func start() -> Bool {
        guard eventTap == nil else { return true }

        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let manager = Unmanaged<PushToTalkHotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                return manager.handle(type: type, event: event)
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
        thread.name = "com.bring.toolkit.voiceflow.eventtap"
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
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        // Suspenso enquanto o usuário grava um atalho na janela de Ajustes.
        if HotkeyGate.suspended {
            if held { held = false; dispatch { $0.onStop?() } }
            return Unmanaged.passUnretained(event)
        }

        let flags = event.flags

        if type == .flagsChanged {
            // Soltar qualquer modificador do chord encerra a gravação.
            if held && !flags.contains(requiredModifiers) {
                held = false
                dispatch { $0.onStop?() }
            }
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard keyCode == triggerKeyCode else { return Unmanaged.passUnretained(event) }

        if type == .keyDown {
            if held { return nil }   // auto-repeat do trigger enquanto segura — engole
            if flags.contains(requiredModifiers) {
                held = true
                dispatch { $0.onStart?() }
                return nil           // engole para não digitar o espaço
            }
        }

        if type == .keyUp && held {
            held = false
            dispatch { $0.onStop?() }
            return nil
        }

        return Unmanaged.passUnretained(event)
    }

    /// Executa o trabalho de UI na main thread, fora do caminho síncrono do HID.
    private func dispatch(_ work: @escaping (PushToTalkHotkeyManager) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            work(self)
        }
    }
}
