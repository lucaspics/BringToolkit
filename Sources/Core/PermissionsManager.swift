import AppKit
import ApplicationServices
import AVFoundation
import CoreGraphics
import Speech

/// Checagem e solicitação das permissões TCC necessárias:
/// - Acessibilidade: para o event tap e para focar/levantar janelas de outros apps.
/// - Gravação de Tela: para capturar as miniaturas via ScreenCaptureKit.
/// - Microfone + Reconhecimento de Fala: para o ditado por voz (Voice Flow).
enum PermissionsManager {

    @discardableResult
    static func ensureAccessibility(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func hasScreenRecording() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    @discardableResult
    static func ensureScreenRecording() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        // Dispara o diálogo do sistema (uma vez por sessão).
        return CGRequestScreenCaptureAccess()
    }

    static func hasMicrophone() -> Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    /// Dispara o diálogo de Microfone na primeira vez; nas demais só reporta o estado.
    static func ensureMicrophone(_ completion: ((Bool) -> Void)? = nil) {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            completion?(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async { completion?(granted) }
            }
        default:
            completion?(false)
        }
    }

    static func hasSpeechRecognition() -> Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    /// Dispara o diálogo de Reconhecimento de Fala na primeira vez.
    static func ensureSpeechRecognition(_ completion: ((Bool) -> Void)? = nil) {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            completion?(true)
        case .notDetermined:
            SFSpeechRecognizer.requestAuthorization { status in
                DispatchQueue.main.async { completion?(status == .authorized) }
            }
        default:
            completion?(false)
        }
    }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openMicrophoneSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
    }

    static func openSpeechRecognitionSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")
    }

    /// Melhor-esforço: lê o estado do Ditado do sistema (para exibição/diagnóstico).
    /// NÃO usar como bloqueio — a chave varia entre versões do macOS. Nesta versão o
    /// estado fica em `com.apple.assistant.support` → "Dictation Enabled".
    static func isDictationEnabled() -> Bool {
        UserDefaults(suiteName: "com.apple.assistant.support")?
            .bool(forKey: "Dictation Enabled") ?? false
    }

    /// Abre Ajustes do Teclado (onde fica o toggle de Ditado).
    static func openDictationSettings() {
        open("x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
    }

    static func openScreenRecordingSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }

    private static func open(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }
}
