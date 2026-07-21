import AVFoundation
import Speech

/// Transcrição via SFSpeechRecognizer alimentado pelos buffers do AudioEngineRecorder.
/// Preferência por reconhecimento **on-device** (grátis e offline) quando o idioma
/// suporta; caso contrário usa o serviço gratuito da Apple.
final class SpeechTranscriber {
    /// Transcrição parcial ao vivo (main thread), para exibir no HUD.
    var onPartial: ((String) -> Void)?
    /// Erro do reconhecedor (main thread) — ex.: Ditado desligado no sistema.
    var onError: ((NSError) -> Void)?

    /// Melhor locale de fala para este usuário: prioriza português; cai para os
    /// idiomas preferidos do sistema e, por fim, inglês. Evita chumbar um idioma.
    static func preferredLocale() -> Locale {
        let supported = SFSpeechRecognizer.supportedLocales()
        func norm(_ s: String) -> String { s.replacingOccurrences(of: "_", with: "-").lowercased() }

        let candidates = ["pt-BR", "pt-PT"] + Locale.preferredLanguages
        for id in candidates {
            if let exact = supported.first(where: { norm($0.identifier) == norm(id) }) {
                return exact
            }
            let lang = norm(id).prefix(2)
            if let byLang = supported.first(where: { norm($0.identifier).hasPrefix(lang) }) {
                return byLang
            }
        }
        return Locale(identifier: "en-US")
    }

    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    private var latestText = ""
    private var completion: ((String) -> Void)?
    private var delivered = false
    private var timeoutWork: DispatchWorkItem?
    private var appendedBuffers = 0

    /// Prepara uma nova sessão de reconhecimento (uma por ditado).
    func start(locale: Locale = SpeechTranscriber.preferredLocale()) {
        reset()

        let recognizer = SFSpeechRecognizer(locale: locale)
            ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        VFLog.log("start: locale=\(locale.identifier) auth=\(SFSpeechRecognizer.authorizationStatus().rawValue) "
                  + "recognizer=\(recognizer != nil) available=\(recognizer?.isAvailable ?? false) "
                  + "onDevice=\(recognizer?.supportsOnDeviceRecognition ?? false)")
        guard let recognizer, recognizer.isAvailable else {
            VFLog.log("ERRO: reconhecedor indisponível para \(locale.identifier).")
            self.recognizer = nil
            return
        }
        self.recognizer = recognizer

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request.addsPunctuation = true
        self.request = request

        VFLog.log("transcrevendo em \(recognizer.locale.identifier) "
                  + (request.requiresOnDeviceRecognition ? "(on-device)" : "(serviço Apple)"))

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let result {
                    self.latestText = result.bestTranscription.formattedString
                    VFLog.log("resultado parcial=\(!result.isFinal) texto=\"\(self.latestText)\"")
                    self.onPartial?(self.latestText)
                    if result.isFinal { self.deliver() }
                }
                if let error {
                    let ns = error as NSError
                    VFLog.log("ERRO da task: \(error.localizedDescription) [\(ns.domain) \(ns.code)]")
                    // Só reporta erro se ainda não entregamos texto (evita ruído no fim normal).
                    if !self.delivered { self.onError?(ns) }
                    self.deliver()
                }
            }
        }
    }

    /// Chamado pela thread de áudio com cada buffer capturado.
    func append(_ buffer: AVAudioPCMBuffer) {
        guard let request else { return }
        request.append(buffer)
        appendedBuffers += 1
    }

    /// Encerra o áudio e devolve o texto final (ou o melhor parcial após timeout).
    func finish(_ completion: @escaping (String) -> Void) {
        self.completion = completion
        VFLog.log("finish: buffers apendados=\(appendedBuffers) request=\(request != nil)")
        guard request != nil else {
            deliver()   // sessão nunca iniciou (reconhecedor indisponível)
            return
        }
        request?.endAudio()

        // O resultado final pode nunca chegar (ex.: silêncio total); entrega o melhor
        // parcial depois de um tempo razoável.
        let work = DispatchWorkItem { [weak self] in self?.deliver() }
        timeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: work)
    }

    func cancel() {
        completion = nil
        reset()
    }

    private func deliver() {
        guard !delivered else { return }
        delivered = true
        timeoutWork?.cancel()
        let text = latestText
        let done = completion
        VFLog.log("deliver: texto final=\"\(text)\" (\(text.count) chars)")
        reset()
        done?(text)
    }

    private func reset() {
        task?.cancel()
        task = nil
        request = nil
        recognizer = nil
        latestText = ""
        completion = nil
        delivered = false
        appendedBuffers = 0
        timeoutWork?.cancel()
        timeoutWork = nil
    }
}
