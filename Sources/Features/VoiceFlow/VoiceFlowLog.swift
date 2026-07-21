import Foundation

/// Log do Voice Flow: NSLog + arquivo em ~/Library/Logs/BringToolkit.log,
/// para diagnosticar transcrição mesmo quando o app roda fora do terminal.
enum VFLog {
    private static let url = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/BringToolkit.log")
    private static let queue = DispatchQueue(label: "com.bring.toolkit.voiceflow.log")
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    static func log(_ message: String) {
        NSLog("[VoiceFlow] \(message)")
        let line = "\(formatter.string(from: Date())) [VoiceFlow] \(message)\n"
        queue.async {
            guard let data = line.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            } else {
                try? data.write(to: url)
            }
        }
    }
}
