import Foundation

public enum TabTitle {
    public static let fallback = "zsh"

    public static func automatic(directory: String?, home: String?) -> String {
        guard let directory, directory.hasPrefix("/") else { return fallback }
        let path = withoutTrailingSlashes(directory)
        if let home, home.hasPrefix("/"), path == withoutTrailingSlashes(home) { return "~" }
        return path.split(separator: "/").last.map(String.init) ?? "/"
    }

    private static func withoutTrailingSlashes(_ path: String) -> String {
        String(path.reversed().drop(while: { $0 == "/" }).reversed())
    }

    public static func customName(from input: String) -> String? {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    public static func display(customName: String?, automatic: String) -> String {
        customName ?? automatic
    }

    public static func legacyCustomName(from name: String) -> String? {
        guard let name = customName(from: name) else { return nil }
        if name.wholeMatch(of: /tab [0-9]+/) != nil { return nil }
        return name
    }
}
