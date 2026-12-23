import Foundation

public enum WorktreeStartFolder {
    public static func containing(
        folder: String,
        worktreePaths: [String],
        resolve: (String) -> String = WorktreeStartFolder.canonical,
    ) -> String? {
        let folderComponents = URL(filePath: resolve(folder)).pathComponents
        var deepestPath: String?
        var deepestCount = 0
        for path in worktreePaths {
            let components = URL(filePath: resolve(path)).pathComponents
            if components.count > deepestCount, folderComponents.starts(with: components) {
                deepestPath = path
                deepestCount = components.count
            }
        }
        return deepestPath
    }

    public static func startFolder(
        choosing worktreePath: String,
        currentFolder: String,
        worktreePaths: [String],
        resolve: (String) -> String = WorktreeStartFolder.canonical,
    ) -> String {
        containing(folder: currentFolder, worktreePaths: worktreePaths, resolve: resolve) == worktreePath
            ? currentFolder
            : worktreePath
    }

    public static func canonical(_ path: String) -> String {
        URL(filePath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }
}
