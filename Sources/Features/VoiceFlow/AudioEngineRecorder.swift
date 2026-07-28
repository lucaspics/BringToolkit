import AVFoundation

/// Captura o microfone com AVAudioEngine enquanto o push-to-talk está pressionado.
/// Um único tap no input node serve dois consumidores:
/// - `onBuffer` (thread de áudio): buffers PCM crus para o SpeechTranscriber.
/// - `onLevel` (main thread): nível RMS normalizado 0–1 para animar o waveform.
final class AudioEngineRecorder {
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    var onLevel: ((Float) -> Void)?

    /// Um engine NOVO por sessão. O inputNode de um AVAudioEngine reaproveitado carrega o
    /// formato do hardware de quando o nó foi criado; se a entrada mudar de taxa entre dois
    /// ditados (AirPods entrando em modo de voz, troca de microfone, outro app abrindo a
    /// entrada), esse formato fica velho e o AVFAudio aborta o processo ao instalar o tap.
    private var engine: AVAudioEngine?
    private(set) var isRunning = false

    enum RecorderError: LocalizedError {
        case noInput
        /// Exceção ObjC do AVFAudio (formato inválido, dispositivo sumindo no meio, etc).
        case audioSystem(String)

        var errorDescription: String? {
            switch self {
            case .noInput:
                return "Nenhuma entrada de áudio disponível."
            case .audioSystem(let reason):
                return "Falha no sistema de áudio: \(reason)"
            }
        }
    }

    func start() throws {
        guard !isRunning else { return }

        let engine = AVAudioEngine()
        let input = engine.inputNode
        // Formato REAL do hardware neste instante (não o do nó, que pode estar defasado).
        let hwFormat = input.inputFormat(forBus: 0)
        // Sem permissão de microfone (ou sem dispositivo) o formato vem zerado.
        guard hwFormat.sampleRate > 0, hwFormat.channelCount > 0 else {
            throw RecorderError.noInput
        }

        // `format: nil` → o tap usa o formato do próprio barramento. Passar um formato
        // explícito faz o AVFAudio reconfigurar o nó (SetOutputFormat) e lançar exceção
        // quando ele não bate com o hardware naquele microssegundo — era exatamente esse
        // o crash. O tap ainda entrega buffers no formato nativo da entrada.
        if let exception = BTCatchingObjCException({
            input.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
                guard let self else { return }
                self.onBuffer?(buffer)
                let level = Self.normalizedLevel(of: buffer)
                DispatchQueue.main.async { self.onLevel?(level) }
            }
            engine.prepare()
        }) {
            throw RecorderError.audioSystem(exception.reason ?? exception.name.rawValue)
        }

        // engine.start() devolve NSError no caso normal, mas também pode lançar exceção
        // ObjC se o dispositivo de entrada mudar entre o prepare e o start.
        var startError: Error?
        let exception = BTCatchingObjCException {
            do { try engine.start() } catch { startError = error }
        }
        if let exception {
            Self.teardown(engine)
            throw RecorderError.audioSystem(exception.reason ?? exception.name.rawValue)
        }
        if let startError {
            Self.teardown(engine)
            throw startError
        }

        self.engine = engine
        isRunning = true
    }

    func stop() {
        guard isRunning, let engine else {
            self.engine = nil
            isRunning = false
            return
        }
        isRunning = false
        self.engine = nil
        Self.teardown(engine)
    }

    /// Desmonta o engine sem risco de derrubar o app (remover tap de um nó cujo
    /// dispositivo já sumiu também lança exceção ObjC).
    private static func teardown(_ engine: AVAudioEngine) {
        _ = BTCatchingObjCException {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
    }

    /// RMS do buffer mapeado de dB (-50…0) para 0…1, para as barras responderem
    /// bem tanto à fala baixa quanto à alta.
    private static func normalizedLevel(of buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData?[0] else { return 0 }
        let n = Int(buffer.frameLength)
        guard n > 0 else { return 0 }

        var sum: Float = 0
        for i in 0..<n {
            let sample = data[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(n))
        let db = 20 * log10(max(rms, 1e-7))
        return max(0, min(1, (db + 50) / 50))
    }
}
