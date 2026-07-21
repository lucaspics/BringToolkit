# BringToolkit

Coleção de utilitários nativos para macOS que trazem "superpoderes" estilo Windows — um
*PowerToys para Mac*. Cada recurso é um **módulo** independente, iniciado por um único app
que aparece no **Dock** e na **barra de menus** (ícone/logo em `Assets/logo.png`, convertido
em `.icns` pelo `build.sh`).

Implementação própria em Swift/AppKit (do zero). Ferramentas de referência (ex.: AltTab) foram
usadas apenas como inspiração conceitual — nenhum código copiado.

## Módulos

| Módulo | Atalho | Status |
|---|---|---|
| **Window Switcher** — troca entre janelas com miniaturas (estilo Alt+Tab) | `⌥Tab` | ✅ |
| **Clipboard History** — histórico de área de transferência (estilo Win+V) | `⌘⇧V` | ✅ |
| **Key Remap** — remaps 1:1 e presets de ação (janela, abrir apps) | — (via Ajustes) | ✅ |
| **Voice Flow** — ditado por voz push-to-talk (estilo Wispr Flow, 100% grátis/offline) | segurar `⌥Space` | ✅ |

Todos os atalhos e os remaps são configuráveis na janela de **Ajustes** (persistem em `UserDefaults`).

### Window Switcher

Segure **⌥ (Option)** e toque **Tab** → HUD com miniaturas das janelas do Space atual.
Continue tocando Tab para navegar; **solte ⌥** para focar. **⌥⇧Tab** volta; **Esc** cancela.
Também dá pra usar o **mouse**: passar o cursor sobre uma janela a destaca; **clicar** foca direto.

### Clipboard History

**⌘⇧V** abre o histórico dos últimos 10 itens copiados (texto e imagens). Navegue com
**⌘⇧V** de novo / **↑ ↓**, ou tecle o **número** do item (1–9, 0). **Enter** cola no app em foco;
**clicar** também cola; **Esc** fecha. Nos itens de **imagem**, um botão **"Salvar no desktop"**
grava o PNG direto na Mesa. Usa `⌘⇧V` (e não `⌘V`) porque `⌘V` é o colar do sistema —
interceptá-lo quebraria o colar normal. O gatilho fica em `ClipboardHotkeyManager` (keyCode do V + `⌘⇧`).

### Key Remap

Remaps manuais **1:1** (tecla → tecla) e presets de **ação** estilo Windows: snap de janela
(⇧⌘setas), abrir Finder/Terminal/Monitor de Atividade, e ⌦ apaga arquivos no Finder. Cada preset
tem uma lista de **exceções por app** nos Ajustes.

Os presets de **navegação/edição de texto** (Home/End, Ctrl+seta, Ctrl+C/V, Ctrl+S) foram
**removidos de propósito**: fazê-los se comportar bem em toda a variedade de apps (Catalyst,
Electron, terminais, IDEs, VMs, remote desktop) é um problema de domínio que o
[Karabiner-Elements](https://karabiner-elements.pqrs.org) já resolve de forma madura. Para esses,
use o Karabiner.

### Voice Flow (ditado por voz)

**Segure ⌥Space** e fale → um HUD flutuante mostra ondas de áudio responsivas ao microfone
e a transcrição parcial ao vivo. **Solte** → o texto transcrito é limpo (pontuação,
capitalização, comandos falados como "vírgula" e "nova linha", remoção de muletas) e
inserido no app em foco. Nada de nuvem paga:

- **STT**: `SFSpeechRecognizer` da Apple, **on-device** quando o idioma suporta.
- **Refino**: regras determinísticas por padrão; opcionalmente um **LLM local** via
  [Ollama](https://ollama.com) (`localhost:11434`), com fallback automático para as regras.

O atalho é configurável nos Ajustes. A inserção usa o pasteboard + ⌘V sintético, mas o
conteúdo anterior do clipboard é preservado e o ditado não entra no Histórico do Clipboard.

## Pré-requisitos

Selecionar o Xcode completo (para os frameworks e assinatura) — feito automaticamente pelo
`build.sh` via `DEVELOPER_DIR`. Se preferir fixar no sistema:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

Requer macOS 15+ (arm64).

## Build & Run

```bash
./build.sh   # compila todos os módulos + monta BringToolkit.app + assina ad-hoc
./run.sh     # abre o app
```

Na primeira execução, conceda em **Ajustes → Privacidade e Segurança**:

- **Acessibilidade** — atalhos globais e foco de janelas (obrigatório).
- **Gravação de Tela** — miniaturas das janelas.
- **Microfone** e **Reconhecimento de Fala** — ditado por voz (Voice Flow).

O event tap inicia sozinho assim que a Acessibilidade é concedida (sem precisar reabrir).

## Estrutura

```
Sources/
├── App/                     # entrada + coordenador dos módulos
│   ├── main.swift
│   └── AppDelegate.swift
├── Core/                    # infra compartilhada entre módulos
│   ├── Feature.swift        # protocolo que todo módulo implementa
│   └── PermissionsManager.swift
└── Features/
    ├── VoiceFlow/           # módulo de ditado por voz (push-to-talk)
    │   ├── VoiceFlowFeature.swift        # ponto de entrada do módulo
    │   ├── PushToTalkHotkeyManager.swift # CGEventTap segurar/soltar ⌥Space
    │   ├── AudioEngineRecorder.swift     # AVAudioEngine (buffers + nível RMS)
    │   ├── SpeechTranscriber.swift       # SFSpeechRecognizer on-device
    │   ├── TextRefiner.swift             # regras + LLM local (Ollama) opcional
    │   ├── WaveformPanel.swift           # HUD flutuante
    │   ├── WaveformView.swift            # ondas responsivas ao microfone
    │   └── VoiceFlowController.swift     # orquestra gravar→transcrever→inserir
    └── WindowSwitcher/      # módulo Alt+Tab
        ├── WindowSwitcherFeature.swift   # ponto de entrada do módulo
        ├── HotkeyManager.swift           # CGEventTap ⌥+Tab
        ├── WindowEnumerator.swift        # CGWindowList + ativação via AX API
        ├── WindowInfo.swift
        ├── ThumbnailCapturer.swift       # ScreenCaptureKit
        ├── SwitcherPanel.swift
        ├── SwitcherView.swift
        └── SwitcherController.swift
```

**Adicionar um módulo novo:** criar `Sources/Features/<Nome>/` com um tipo que implemente
`Feature`, e registrá-lo no array `features` do `AppDelegate`.

## Notas conhecidas

- **Conflito de atalho:** o AltTab oficial também usa ⌥Tab. Desative um dos dois ao testar.
- **Re-conceder permissão após rebuild:** a assinatura ad-hoc muda a cada build, então o macOS
  pode pedir para reautorizar. Esperado neste estágio.
- **Latência das miniaturas:** o HUD aparece na hora com os ícones dos apps; as miniaturas reais
  preenchem conforme o ScreenCaptureKit responde.
