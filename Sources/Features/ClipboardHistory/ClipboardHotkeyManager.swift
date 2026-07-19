import AppKit
import CoreGraphics

/// Atalho global do histórico de clipboard (⌘⇧V) + navegação enquanto o HUD está aberto.
/// Mesmo padrão do switcher: tap numa thread dedicada, callback trivial, trabalho na main.
final class ClipboardHotkeyManager {
    var onOpen: (() -> Void)?
    var onNext: (() -> Void)?
    var onPrev: (() -> Void)?
    var onPaste: (() -> Void)?
    var onCancel: (() -> Void)?
    var onSelect: ((Int) -> Void)?
    var isOpen: (() -> Bool)?

    /// Gatilho configurável para abrir o histórico. Padrão: ⌘⇧V.
    var requiredModifiers: CGEventFlags = [.maskCommand, .maskShift]
    var triggerKeyCode: Int64 = 9

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var tapThread: Thread?
    private var tapRunLoop: CFRunLoop?

    private let kReturn: Int64 = 36
    private let kEnter: Int64 = 76
    private let kEscape: Int64 = 53
    private let kDown: Int64 = 125
    private let kUp: Int64 = 126

    @discardableResult
    func start() -> Bool {
        guard eventTap == nil else { return true }

        let mask = (1 << CGEventType.keyDown.rawValue)
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let manager = Unmanaged<ClipboardHotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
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
        thread.name = "com.bring.toolkit.clipboardtap"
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
        guard type == .keyDown else { return Unmanaged.passUnretained(event) }

        // Suspenso enquanto o usuário grava um atalho na janela de Ajustes.
        if HotkeyGate.suspended { return Unmanaged.passUnretained(event) }

        let flags = event.flags
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        let open = isOpen?() ?? false

        // Gatilho configurável (padrão ⌘⇧V) — abre; se já aberto, avança.
        if flags.contains(requiredModifiers) && keyCode == triggerKeyCode {
            if isRepeat { return nil }
            dispatch { open ? $0.onNext?() : $0.onOpen?() }
            return nil
        }

        // Enquanto aberto, captura a navegação.
        if open {
            switch keyCode {
            case kDown:
                dispatch { $0.onNext?() }; return nil
            case kUp:
                dispatch { $0.onPrev?() }; return nil
            case kReturn, kEnter:
                dispatch { $0.onPaste?() }; return nil
            case kEscape:
                dispatch { $0.onCancel?() }; return nil
            default:
                if let index = digitIndex(for: keyCode) {
                    dispatch { $0.onSelect?(index) }; return nil
                }
            }
        }

        return Unmanaged.passUnretained(event)
    }

    /// 1…9 selecionam os itens 0…8; 0 seleciona o 10º (índice 9).
    private func digitIndex(for keyCode: Int64) -> Int? {
        switch keyCode {
        case 18: return 0   // 1
        case 19: return 1   // 2
        case 20: return 2   // 3
        case 21: return 3   // 4
        case 23: return 4   // 5
        case 22: return 5   // 6
        case 26: return 6   // 7
        case 28: return 7   // 8
        case 25: return 8   // 9
        case 29: return 9   // 0
        default: return nil
        }
    }

    private func dispatch(_ work: @escaping (ClipboardHotkeyManager) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            work(self)
        }
    }
}
