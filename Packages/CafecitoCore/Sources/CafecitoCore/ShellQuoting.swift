import Foundation

public enum ShellQuoting {
    public static func quote(_ path: String) -> String {
        // Expects absolute paths (drops always are); a quoted relative path starting with '-' could still be read as an option.
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func quoteAll(_ paths: [String]) -> String {
        paths.map(quote).joined(separator: " ")
    }

    public static func filePaths(from urls: [URL]) -> [String] {
        urls.filter(\.isFileURL).map(\.path)
    }
}
