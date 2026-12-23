import CafecitoCore
import Foundation

public extension CaptureHealth.RecorderState {
    init(inspecting recorder: URL?, fileManager: FileManager = .default) {
        guard let recorder, fileManager.fileExists(atPath: recorder.path) else {
            self = .missing
            return
        }
        self = fileManager.isExecutableFile(atPath: recorder.path) ? .ready : .notExecutable
    }
}

enum EventFileAccess {
    static func isWritable(_ file: URL, fileManager: FileManager = .default) -> Bool {
        if fileManager.fileExists(atPath: file.path) {
            return fileManager.isWritableFile(atPath: file.path)
        }
        return fileManager.isWritableFile(atPath: file.deletingLastPathComponent().path)
    }
}
