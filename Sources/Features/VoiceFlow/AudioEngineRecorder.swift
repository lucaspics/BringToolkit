import AVFoundation

/// Captura o microfone com AVAudioEngine enquanto o push-to-talk está pressionado.
/// Um único tap no input node serve dois consumidores:
/// - `onBuffer` (thread de áudio): buffers PCM crus para o SpeechTranscriber.
/// - `onLevel` (main thread): nível RMS normalizado 0–1 para animar o waveform.
final class AudioEngineRecorder {
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    var onLevel: ((Float) -> Void)?

    private let engine = AVAudioEngine()
    private(set) var isRunning = false

    enum RecorderError: Error {
        case noInput
    }

    func start() throws {
        guard !isRunning else { return }

        let input = engine.inputNode
        let hwFormat = input.inputFormat(forBus: 0)   // formato real do hardware de entrada
        let format = input.outputFormat(forBus: 0)
        // Sem permissão de microfone (ou sem dispositivo) o formato vem zerado. Validar o
        // formato de hardware evita a exceção ObjC do installTap/start (que crasharia o app).
        guard hwFormat.sampleRate > 0, hwFormat.channelCount > 0,
              format.sampleRate > 0, format.channelCount > 0 else {
            throw RecorderError.noInput
        }

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            self.onBuffer?(buffer)
            let level = Self.normalizedLevel(of: buffer)
            DispatchQueue.main.async { self.onLevel?(level) }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        isRunning = true
    }

    func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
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
