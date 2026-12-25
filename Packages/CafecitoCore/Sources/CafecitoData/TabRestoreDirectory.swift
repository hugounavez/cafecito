import Foundation

public enum TabRestoreDirectory {
    public static func resolve(
        path: String?,
        tabName: String,
        fileManager: FileManager = .default,
    ) -> (directory: URL, notice: String?) {
        guard let path else { return (NewTabDirectory.home, nil) }
        let resolved = NewTabDirectory.inCurrentFolder(
            of: URL(filePath: path, directoryHint: .isDirectory),
            fileManager: fileManager,
        )
        let notice: String?
        switch resolved.failure {
        case .missing:
            notice = "The folder \(path) for \"\(tabName)\" no longer exists, so it opened in your home folder."
        case .inaccessible, .unavailable:
            notice = "The folder \(path) for \"\(tabName)\" cannot be opened, so it opened in your home folder."
        case nil:
            notice = nil
        }
        return (resolved.directory, notice)
    }
}
