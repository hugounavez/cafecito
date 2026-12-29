import CafecitoCore
import Foundation

public struct EnvironmentRow: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var value: String

    public init(id: UUID = UUID(), name: String, value: String) {
        self.id = id
        self.name = name
        self.value = value
    }
}

public enum UserEnvironment {
    public static let key = "userEnvironment"
    public static let reservedNames: Set<String> = [
        ActivityFiles.environmentKey,
        "ZDOTDIR",
        ZshStartupFiles.userZdotdirKey,
        ZshStartupFiles.pluginDirKey,
        "TERM",
        "COLORTERM",
        "SHELL",
        "_cafecito_dir",
    ]

    public static func isReserved(_ name: String) -> Bool {
        reservedNames.contains(name) || name.hasPrefix("CAFECITO_")
    }

    public static func problems(in rows: [EnvironmentRow]) -> [UUID: String] {
        var problems: [UUID: String] = [:]
        var names = Set<String>()
        for row in rows {
            let name = trimmedName(row.name)
            if name.isEmpty {
                problems[row.id] = "Enter a name"
            } else if !isValidName(name) {
                problems[row.id] = "Names may use letters, digits and underscores and must not start with a digit. '=' and NUL are not allowed."
            } else if isReserved(name) {
                problems[row.id] = "\(name) is set by Cafecito and cannot be changed"
            } else if row.value.utf8.contains(0) {
                problems[row.id] = "The value must not contain a NUL character"
            } else if !names.insert(name).inserted {
                problems[row.id] = "\(name) is already defined above"
            }
        }
        return problems
    }

    public static func entries(from rows: [EnvironmentRow]) -> [String] {
        let problems = problems(in: rows)
        return rows.filter { problems[$0.id] == nil }.map { "\(trimmedName($0.name))=\($0.value)" }
    }

    public static func merge(_ entries: [String], into environment: [String]) -> [String] {
        let names = Set(entries.map(entryName))
        return environment.filter { !names.contains(entryName($0)) } + entries
    }

    public static func load(from defaults: UserDefaults) -> (rows: [EnvironmentRow], notice: String?) {
        guard let stored = defaults.object(forKey: key) else { return ([], nil) }
        if let data = stored as? Data,
           let rows = try? JSONDecoder().decode([EnvironmentRow].self, from: data),
           Set(rows.map(\.id)).count == rows.count
        {
            return (rows, nil)
        }
        return ([], "The saved environment variables could not be read and were ignored.")
    }

    @discardableResult
    public static func save(_ rows: [EnvironmentRow], to defaults: UserDefaults) -> String? {
        guard !rows.isEmpty else {
            defaults.removeObject(forKey: key)
            return nil
        }
        do {
            try defaults.set(JSONEncoder().encode(rows), forKey: key)
            return nil
        } catch {
            return "The environment variables could not be saved."
        }
    }

    public static func entries(in defaults: UserDefaults) -> [String] {
        entries(from: load(from: defaults).rows)
    }

    private static func trimmedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isValidName(_ name: String) -> Bool {
        for (index, scalar) in name.unicodeScalars.enumerated() {
            switch scalar.value {
            case 65 ... 90, 97 ... 122, 95:
                continue
            case 48 ... 57 where index > 0:
                continue
            default:
                return false
            }
        }
        return !name.isEmpty
    }

    private static func entryName(_ entry: String) -> String {
        String(entry.unicodeScalars.prefix { $0 != "=" })
    }
}
