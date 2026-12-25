import Foundation

enum EventFileAccess {
    static func isWritable(_ file: URL, fileManager: FileManager = .default) -> Bool {
        if fileManager.fileExists(atPath: file.path) {
            return fileManager.isWritableFile(atPath: file.path)
        }
        return fileManager.isWritableFile(atPath: file.deletingLastPathComponent().path)
    }
}
