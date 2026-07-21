import Foundation

/// Refina o texto transcrito antes de inseri-lo no app em foco.
protocol TextRefining {
    func refine(_ text: String, appName: String?, completion: @escaping (String) -> Void)
}

// MARK: - Regras (padrão, sempre disponível, 100% offline)

/// Limpeza determinística: comandos falados de pontuação, remoção de muletas,
/// capitalização de frases e normalização de espaços.
struct RuleBasedRefiner: TextRefining {

    /// Comandos falados → símbolo. Aplicados com fronteira de palavra, sem
    /// diferenciar maiúsculas. O espaço antes do comando é absorvido.
    private static let spokenCommands: [(pattern: String, replacement: String)] = [
        ("novo parágrafo|new paragraph", "\n\n"),
        ("nova linha|quebra de linha|new line", "\n"),
        ("ponto e vírgula|ponto e virgula|semicolon", ";"),
        ("ponto de interrogação|ponto de interrogacao|question mark", "?"),
        ("ponto de exclamação|ponto de exclamacao|exclamation mark", "!"),
        ("ponto final|full stop", "."),
        ("dois pontos|colon", ":"),
        ("vírgula|virgula|comma", ","),
    ]

    /// Muletas seguras de remover isoladamente (lista conservadora).
    private static let fillers = "hum+|uhm+|uh+|hmm+|ehh+|ãhn?"

    func refine(_ text: String, appName: String?, completion: @escaping (String) -> Void) {
        completion(Self.apply(to: text))
    }

    static func apply(to input: String) -> String {
        var text = input

        // 1. Comandos falados de pontuação/quebra.
        for (pattern, replacement) in spokenCommands {
            text = text.replacingOccurrences(
                of: "\\s*\\b(?:\(pattern))\\b",
                with: replacement,
                options: [.regularExpression, .caseInsensitive]
            )
        }

        // 2. Muletas.
        text = text.replacingOccurrences(
            of: "\\b(?:\(fillers))\\b[,.]?",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )

        // 3. Espaços: colapsa múltiplos, remove antes de pontuação, apara linhas.
        text = text.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: " +([.,;:!?])", with: "$1", options: .regularExpression)
        text = text.replacingOccurrences(of: " *\\n *", with: "\n", options: .regularExpression)
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // 4. Capitaliza o início do texto e de cada frase.
        text = capitalizingSentences(text)

        return text
    }

    private static func capitalizingSentences(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var result = ""
        result.reserveCapacity(text.count)
        var atSentenceStart = true
        for ch in text {
            if atSentenceStart, ch.isLetter {
                result.append(Character(ch.uppercased()))
                atSentenceStart = false
            } else {
                result.append(ch)
                if ".!?\n".contains(ch) {
                    atSentenceStart = true
                } else if !ch.isWhitespace {
                    atSentenceStart = false
                }
            }
        }
        return result
    }
}

// MARK: - LLM local opcional (Ollama)

/// Polimento por LLM **local e gratuito** via Ollama (`localhost:11434`), se o usuário
/// tiver instalado. Qualquer indisponibilidade/erro/timeout cai silenciosamente nas
/// regras — nunca chama serviço pago, nunca sai da máquina.
struct LocalLLMRefiner: TextRefining {
    private static let base = URL(string: "http://127.0.0.1:11434")!

    func refine(_ text: String, appName: String?, completion: @escaping (String) -> Void) {
        let fallback = { DispatchQueue.main.async { completion(RuleBasedRefiner.apply(to: text)) } }
        guard !text.isEmpty else { return fallback() }

        // Descobre o primeiro modelo instalado (evita chumbar um nome que o usuário não tem).
        firstModel { model in
            guard let model else { return fallback() }
            generate(model: model, text: text, appName: appName) { refined in
                guard let refined, !refined.isEmpty else { return fallback() }
                DispatchQueue.main.async { completion(refined) }
            }
        }
    }

    private func firstModel(_ completion: @escaping (String?) -> Void) {
        var request = URLRequest(url: Self.base.appendingPathComponent("api/tags"))
        request.timeoutInterval = 1.5
        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let models = json["models"] as? [[String: Any]],
                  let name = models.first?["name"] as? String else {
                return completion(nil)
            }
            completion(name)
        }.resume()
    }

    private func generate(model: String, text: String, appName: String?,
                          completion: @escaping (String?) -> Void) {
        let context = appName.map { " O texto será inserido no app \($0)." } ?? ""
        let prompt = """
        Você é um assistente de ditado. Reescreva a transcrição abaixo como texto limpo e natural: \
        corrija pontuação e capitalização, remova muletas e repetições, aplique autocorreções \
        faladas (ex.: "terça, não, quarta" vira "quarta"). NÃO adicione conteúdo novo, NÃO \
        responda ao texto, NÃO explique. Responda APENAS com o texto reescrito, no mesmo idioma.\(context)

        Transcrição: \(text)
        """

        var request = URLRequest(url: Self.base.appendingPathComponent("api/generate"))
        request.httpMethod = "POST"
        request.timeoutInterval = 10
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "model": model,
            "prompt": prompt,
            "stream": false,
        ])

        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let response = json["response"] as? String else {
                return completion(nil)
            }
            completion(response.trimmingCharacters(in: .whitespacesAndNewlines))
        }.resume()
    }
}
