import Foundation

public struct PythonLocator: Sendable {
    private let isExecutable: @Sendable (String) -> Bool
    private let commandLineToolsInstalled: @Sendable () -> Bool

    public init(
        isExecutable: @escaping @Sendable (String) -> Bool = { path in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
                && !isDirectory.boolValue
                && FileManager.default.isExecutableFile(atPath: path)
        },
        commandLineToolsInstalled: @escaping @Sendable () -> Bool = {
            FileManager.default.fileExists(atPath: "/Library/Developer/CommandLineTools/usr/bin/python3")
                || FileManager.default.fileExists(atPath: "/Applications/Xcode.app/Contents/Developer/usr/bin/python3")
        },
    ) {
        self.isExecutable = isExecutable
        self.commandLineToolsInstalled = commandLineToolsInstalled
    }

    public func isAvailable(path: String) -> Bool {
        executable(path: path) != nil
    }

    public func executable(path: String) -> URL? {
        for directory in path.split(separator: ":") {
            let candidate = (String(directory) as NSString).appendingPathComponent("python3")
            if isExecutable(candidate) && (candidate != "/usr/bin/python3" || commandLineToolsInstalled()) {
                return URL(filePath: candidate)
            }
        }
        return nil
    }
}
