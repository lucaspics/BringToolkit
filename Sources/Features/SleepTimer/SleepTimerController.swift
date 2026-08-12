import AppKit

/// Timer para dormir: ⌘⇧L pergunta quantos minutos, mostra uma contagem regressiva
/// discreta no canto da tela e, ao zerar, chama o mesmo sleep do ⌘L (`SystemSleep`).
///
/// Com uma contagem em andamento, o atalho **cancela** (mesmo efeito do X no HUD).
/// Tudo na main thread — `ActionRunner` já despacha para ela.
final class SleepTimerController {
    static let shared = SleepTimerController()

    /// Último valor confirmado, para o prompt já vir preenchido na próxima vez.
    private let lastMinutesKey = "sleepTimerLastMinutes"
    private static let defaultMinutes = 30

    private lazy var prompt: SleepTimerPromptPanel = {
        let panel = SleepTimerPromptPanel()
        panel.onConfirm = { [weak self] minutes in self?.start(minutes: minutes) }
        return panel
    }()

    private lazy var hud: SleepTimerHUD = {
        let panel = SleepTimerHUD()
        panel.onCancel = { [weak self] in self?.cancel() }
        return panel
    }()

    private var ticker: Timer?
    private var deadline: Date?

    private init() {}

    /// Ação do atalho: cancela se já estiver contando, senão abre o prompt.
    func trigger() {
        if deadline != nil { cancel(); return }
        if prompt.isVisible { prompt.dismiss(); return }

        let last = UserDefaults.standard.integer(forKey: lastMinutesKey)
        prompt.present(minutes: last > 0 ? last : Self.defaultMinutes)
    }

    func start(minutes: Int) {
        UserDefaults.standard.set(minutes, forKey: lastMinutesKey)
        ticker?.invalidate()
        deadline = Date().addingTimeInterval(TimeInterval(minutes) * 60)

        hud.present(remaining: TimeInterval(minutes) * 60)
        // 0.25s: o rótulo troca de segundo sem atraso perceptível, e a contagem é
        // sempre derivada do deadline (não acumula erro nem sofre com o sistema ocupado).
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.tick()
        }
        ticker?.tolerance = 0.1
    }

    func cancel() {
        ticker?.invalidate()
        ticker = nil
        deadline = nil
        hud.dismiss()
    }

    private func tick() {
        guard let deadline else { return }
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0 else {
            cancel()
            SystemSleep.now()
            return
        }
        hud.update(remaining: remaining)
    }
}
