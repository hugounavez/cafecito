import Foundation

public enum NewTabDirectory {
    public enum Failure: Error, Equatable, LocalizedError {
        case unavailable
        case missing(String)
        case inaccessible(String)

        public var errorDescription: String? {
            switch self {
            case .unavailable:
                "Could not read the current folder of this tab yet, so the new tab opened in your home folder."
            case let .missing(path):
                "The folder \(path) no longer exists, so the new tab opened in your home folder."
            case let .inaccessible(path):
                "The folder \(path) can no longer be opened, so the new tab opened in your home folder."
            }
        }
    }

    public static var home: URL {
        URL(filePath: NSHomeDirectory(), directoryHint: .isDirectory)
    }

    public static func inCurrentFolder(
        of current: URL?,
        home: URL = NewTabDirectory.home,
        fileManager: FileManager = .default,
    ) -> (directory: URL, failure: Failure?) {
        guard let current else { return (home, .unavailable) }
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: current.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return (home, .missing(current.path))
        }
        guard fileManager.isExecutableFile(atPath: current.path) else {
            return (home, .inaccessible(current.path))
        }
        return (current, nil)
    }
}
