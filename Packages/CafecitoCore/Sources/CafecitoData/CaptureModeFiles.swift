import CafecitoCore
import Foundation

public struct CaptureModeFiles {
    private let fileManager: FileManager

    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    package func read(for eventFile: URL) throws -> CaptureMode {
        let text = try String(contentsOf: url(for: eventFile), encoding: .utf8)
        guard let mode = CaptureMode(rawValue: text) else { throw CocoaError(.fileReadCorruptFile) }
        return mode
    }

    package func write(_ mode: CaptureMode, for eventFile: URL) throws {
        let url = url(for: eventFile)
        do {
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700],
            )
            try Data(mode.rawValue.utf8).write(to: url, options: .atomic)
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            try? fileManager.removeItem(at: url)
            throw error
        }
    }

    private func url(for eventFile: URL) -> URL {
        eventFile.deletingPathExtension().appendingPathExtension(TabFile.Kind.capture.rawValue)
    }
}
