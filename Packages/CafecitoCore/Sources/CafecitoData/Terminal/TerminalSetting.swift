import Foundation

public enum TerminalSetting {
    public static let folderKey = "defaultTabFolder"
    public static let shellKey = "shellPath"

    public static func configuredFolder(in defaults: UserDefaults) -> String {
        (defaults.string(forKey: folderKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func configuredShell(in defaults: UserDefaults) -> String {
        (defaults.string(forKey: shellKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func folderProblem(_ path: String, fileManager: FileManager = .default) -> String? {
        let expanded = expandedPath(path)
        guard !expanded.isEmpty else { return nil }
        let path = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard expanded.hasPrefix("/") else {
            return "The default folder \(path) must be an absolute path"
        }
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: expanded, isDirectory: &isDirectory) else {
            return "The default folder \(path) does not exist"
        }
        guard isDirectory.boolValue else {
            return "The default folder \(path) is not a folder"
        }
        guard fileManager.isExecutableFile(atPath: expanded) else {
            return "The default folder \(path) cannot be opened"
        }
        return nil
    }

    public static func shellProblem(_ path: String, fileManager: FileManager = .default) -> String? {
        let expanded = expandedPath(path)
        guard !expanded.isEmpty else { return nil }
        let path = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard expanded.hasPrefix("/") else {
            return "The shell \(path) must be an absolute path"
        }
        guard fileManager.fileExists(atPath: expanded) else {
            return "The shell \(path) does not exist"
        }
        var target = expanded
        var visited = Set<String>()
        while visited.insert(target).inserted {
            guard let attributes = try? fileManager.attributesOfItem(atPath: target),
                  let type = attributes[.type] as? FileAttributeType
            else {
                break
            }
            if type == .typeRegular {
                return fileManager.isExecutableFile(atPath: expanded) ? nil : "The shell \(path) is not executable"
            }
            guard type == .typeSymbolicLink,
                  let destination = try? fileManager.destinationOfSymbolicLink(atPath: target)
            else {
                break
            }
            target = destination.hasPrefix("/")
                ? destination
                : URL(filePath: target).deletingLastPathComponent().appending(path: destination).path
        }
        return "The shell \(path) is not a file"
    }

    public static func resolveFolder(
        configured: String,
        home: URL = NewTabDirectory.home,
        fileManager: FileManager = .default,
    ) -> (directory: URL, notice: String?) {
        let expanded = expandedPath(configured)
        guard !expanded.isEmpty else { return (home, nil) }
        if let problem = folderProblem(configured, fileManager: fileManager) {
            return (home, "\(problem), so the new tab opened in your home folder.")
        }
        return (URL(filePath: expanded, directoryHint: .isDirectory), nil)
    }

    public static func resolveShell(
        configured: String,
        loginShell: String? = ProcessInfo.processInfo.environment["SHELL"],
        fileManager: FileManager = .default,
    ) -> (path: String, notice: String?) {
        let login = expandedPath(loginShell ?? "")
        let fallback = !login.isEmpty && shellProblem(login, fileManager: fileManager) == nil ? login : "/bin/zsh"
        let expanded = expandedPath(configured)
        guard !expanded.isEmpty else { return (fallback, nil) }
        if let problem = shellProblem(configured, fileManager: fileManager) {
            return (fallback, "\(problem), so the new tab started \(fallback) instead.")
        }
        return (expanded, nil)
    }

    private static func expandedPath(_ path: String) -> String {
        (path.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
    }
}
