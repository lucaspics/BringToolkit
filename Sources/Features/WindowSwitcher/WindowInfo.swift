import AppKit

/// Modelo de uma janela candidata à troca.
struct WindowInfo {
    let windowID: CGWindowID
    let pid: pid_t
    let appName: String
    let title: String
    let frame: CGRect        // coordenadas globais top-left (padrão do CGWindowList)
    let appIcon: NSImage?
    var thumbnail: NSImage?
}
