import Foundation

public enum ClaudeWrapperSetting {
    public static let key = "wrapClaude"
    public static let defaultValue = true

    public static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? defaultValue
    }
}
