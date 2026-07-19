import AppKit

// Ponto de entrada. App tipo "agent" (accessory): sem ícone no Dock, presença via barra de menus.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
