import Foundation

public struct TabLayout: Codable, Sendable, Equatable {
    public static let currentVersion = 2

    public var version: Int
    public var tabs: [Tab]
    public var selected: UUID?

    public init(version: Int = currentVersion, tabs: [Tab], selected: UUID?) {
        self.version = version
        self.tabs = tabs
        self.selected = selected
    }

    public struct Tab: Codable, Sendable, Equatable {
        public var id: UUID
        public var name: String
        public var directory: String?
        public var customName: String?

        public init(id: UUID, name: String, directory: String?, customName: String? = nil) {
            self.id = id
            self.name = name
            self.directory = directory
            self.customName = customName
        }
    }
}
