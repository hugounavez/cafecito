import Foundation

public enum TabLayoutRestore {
    public static let maxTabs = 50
    private static let legacyVersion = 1

    public struct Restored: Equatable, Sendable {
        public var layout: TabLayout
        public var notices: [String]
    }

    public enum Failure: Error, Equatable, LocalizedError {
        case unreadable(String)
        case unsupportedVersion(Int)

        public var errorDescription: String? {
            switch self {
            case let .unreadable(reason):
                "Could not read your saved tabs: \(reason)"
            case let .unsupportedVersion(version):
                "Your saved tabs use an unsupported version (\(version))."
            }
        }
    }

    private struct VersionProbe: Decodable {
        let version: Int
    }

    public static func restore(from data: Data) -> Result<Restored, Failure> {
        let decoder = JSONDecoder()
        var layout: TabLayout
        do {
            let version = try decoder.decode(VersionProbe.self, from: data).version
            guard version == legacyVersion || version == TabLayout.currentVersion else {
                return .failure(.unsupportedVersion(version))
            }
            layout = try decoder.decode(TabLayout.self, from: data)
        } catch {
            return .failure(.unreadable(String(describing: error)))
        }

        var notices: [String] = []
        var ids: Set<UUID> = []
        var kept: [TabLayout.Tab] = []
        for var tab in layout.tabs {
            guard layout.version != legacyVersion || TabTitle.customName(from: tab.name) != nil else {
                notices.append("A tab with a blank name was not restored.")
                continue
            }
            if let directory = tab.directory, !directory.hasPrefix("/") {
                notices.append("The tab \"\(tab.name)\" was not restored because its saved folder \"\(directory)\" is not an absolute path.")
                continue
            }
            guard ids.insert(tab.id).inserted else {
                notices.append("The tab \"\(tab.name)\" was not restored because its ID is duplicated.")
                continue
            }
            if layout.version == legacyVersion {
                tab.customName = TabTitle.legacyCustomName(from: tab.name)
            } else {
                tab.customName = tab.customName.flatMap { TabTitle.customName(from: $0) }
            }
            kept.append(tab)
        }
        if kept.count > maxTabs {
            notices.append("\(kept.count - maxTabs) tabs were not restored because the limit is \(maxTabs).")
            kept = Array(kept.prefix(maxTabs))
        }
        layout.version = TabLayout.currentVersion
        layout.tabs = kept
        if !kept.contains(where: { $0.id == layout.selected }) {
            layout.selected = nil
        }
        return .success(Restored(layout: layout, notices: notices))
    }
}
