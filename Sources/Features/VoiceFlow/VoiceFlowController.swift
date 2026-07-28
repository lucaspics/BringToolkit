import AppKit
import AVFoundation

/// Orquestra o ciclo do ditado: segurar → grava + HUD com ondas → soltar →
/// transcreve (on-device) → refina (regras / LLM local) → insere no app em foco.
final class VoiceFlowController {
    private let recorder = AudioEngineRecorder()
    private let transcriber = SpeechTranscriber()
    private let panel = WaveformPanel()

    private var isDictating = false
    private var frontmostAppName: String?
    private var alertShowing = false

    init() {
        recorder.onBuffer = { [weak self] buffer in self?.transcriber.append(buffer) }
        recorder.onLevel = { [weak self] level in self?.panel.push(level: level) }
        transcriber.onPartial = { [weak self] text in
            guard let self, self.isDictating, !text.isEmpty else { return }
            self.panel.setStatus(text)
        }
        transcriber.onError = { [weak self] error in
            // Ditado do sistema desligado → o reconhecedor não funciona. Orienta o usuário.
            if error.domain == "kLSRErrorDomain" && error.code == 201 {
                self?.promptEnableDictation()
            }
        }
    }

    /// Push-to-talk pressionado.
    func beginDictation() {
        guard !isDictating else { return }

        // Sem microfone conectado, iniciar o AVAudioEngine lança uma exceção Objective-C
        // (não capturável por try) e derruba o app. Barra antes, checando o dispositivo, e
        // mostra o HUD com o mic vermelho + "Nenhum microfone detectado".
        guard AVCaptureDevice.default(for: .audio) != nil else {
            VFLog.log("beginDictation abortado: nenhum microfone disponível")
            panel.presentNoMicrophone()
            return
        }

        guard ensurePermissions() else { return }

        // O painel é nonactivating, então o app em foco (destino do texto) não muda.
        frontmostAppName = NSWorkspace.shared.frontmostApplication?.localizedName

        transcriber.start()
        do {
            try recorder.start()
        } catch {
            // Entrada indisponível ou reconfigurada no meio (troca de dispositivo, outro
            // app tomando o mic). Antes isso virava exceção ObjC e derrubava o app.
            VFLog.log("Falha ao iniciar captura de áudio: \(error.localizedDescription)")
            transcriber.cancel()
            panel.presentError("Não consegui acessar o microfone")
            NSSound.beep()
            return
        }

        isDictating = true
        panel.present()
    }

    /// Push-to-talk solto.
    func endDictation() {
        guard isDictating else { return }
        isDictating = false

        recorder.stop()
        panel.showProcessing()

        let appName = frontmostAppName
        transcriber.finish { [weak self] rawText in
            guard let self else { return }
            let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            VFLog.log("controller recebeu texto=\"\(text)\" → inserindo=\(!text.isEmpty)")
            guard !text.isEmpty else {
                self.panel.dismiss()
                return
            }
            self.refiner().refine(text, appName: appName) { refined in
                self.panel.dismiss()
                let final = refined.isEmpty ? text : refined
                self.insert(final)
            }
        }
    }

    // MARK: - Refinador

    private func refiner() -> TextRefining {
        SettingsStore.shared.voiceFlowLLMEnabled ? LocalLLMRefiner() : RuleBasedRefiner()
    }

    // MARK: - Permissões

    /// Verifica só as permissões TCC reais (Microfone + Fala). O estado do Ditado do
    /// sistema NÃO é usado como bloqueio — a chave de defaults varia entre versões do
    /// macOS e dava falso-negativo. Se o Ditado estiver off, o reconhecedor devolve
    /// `kLSRErrorDomain 201` e o `onError` orienta o usuário então.
    private func ensurePermissions() -> Bool {
        guard PermissionsManager.hasMicrophone() && PermissionsManager.hasSpeechRecognition() else {
            PermissionsManager.ensureMicrophone { granted in
                if !granted { PermissionsManager.openMicrophoneSettings() }
            }
            PermissionsManager.ensureSpeechRecognition { granted in
                if !granted { PermissionsManager.openSpeechRecognitionSettings() }
            }
            NSSound.beep()
            return false
        }
        return true
    }

    /// Alerta acionável explicando que o Ditado precisa ser ativado, e abre os Ajustes
    /// do Teclado. Não há API para ligar o Ditado programaticamente — é o usuário quem liga.
    /// O próprio modal impede empilhar; `alertShowing` evita reentrância no mesmo aperto.
    private func promptEnableDictation() {
        if isDictating {
            isDictating = false
            recorder.stop()
            transcriber.cancel()
            panel.dismiss()
        }
        guard !alertShowing else { return }
        alertShowing = true
        defer { alertShowing = false }

        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Ative o Ditado para usar o ditado por voz"
        alert.informativeText = "O reconhecimento de fala da Apple (gratuito) só funciona com o "
            + "Ditado do sistema ligado.\n\nEm Ajustes do Sistema → Teclado → Ditado, ligue o Ditado "
            + "(e, se quiser transcrever em português, adicione o idioma Português). Depois é só "
            + "segurar o atalho e falar."
        alert.addButton(withTitle: "Abrir Ajustes do Teclado")
        alert.addButton(withTitle: "Agora não")
        if alert.runModal() == .alertFirstButtonReturn {
            PermissionsManager.openDictationSettings()
        }
    }

    // MARK: - Inserção

    /// Insere via pasteboard + ⌘V sintético, preservando o conteúdo anterior do
    /// pasteboard e sem contaminar o Histórico do Clipboard (PasteboardGate).
    private func insert(_ text: String) {
        let pb = NSPasteboard.general
        PasteboardGate.suppressed = true

        // Snapshot do conteúdo atual para restaurar depois do paste.
        let saved: [NSPasteboardItem] = (pb.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) {
                    copy.setData(data, forType: type)
                }
            }
            return copy
        }

        pb.clearContents()
        pb.setString(text, forType: .string)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            PasteSimulator.paste()
        }
        // Restaura após o app de destino já ter lido o pasteboard.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            pb.clearContents()
            if !saved.isEmpty { pb.writeObjects(saved) }
            // Janela extra para o ClipboardMonitor (poll de 0.4s) ver e ignorar a restauração.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                PasteboardGate.suppressed = false
            }
        }
    }
}
