import Foundation

public enum DroppedImageError: Error, Equatable, LocalizedError, Sendable {
    case tooLargeFile(bytes: Int)
    case tooLargeImage(width: Int, height: Int)
    case unreadable
    case cannotSave(String)

    public var errorDescription: String? {
        switch self {
        case let .tooLargeFile(bytes):
            "The dropped image is too large (\((bytes + 999_999) / 1_000_000) MB, limit \(DroppedImagePolicy.maximumBytes / 1_000_000) MB)."
        case let .tooLargeImage(width, height):
            "The dropped image has too many pixels (\(width) x \(height), limit \(DroppedImagePolicy.maximumPixels / 1_000_000) megapixels)."
        case .unreadable:
            "The dropped image could not be read."
        case let .cannotSave(reason):
            "The dropped image could not be saved: \(reason)"
        }
    }
}

public enum DroppedImagePolicy {
    public struct File: Equatable, Sendable {
        public let name: String
        public let modified: Date

        public init(name: String, modified: Date) {
            self.name = name
            self.modified = modified
        }
    }

    public static let maximumAge: TimeInterval = 24 * 60 * 60
    public static let maximumCount = 50
    public static let maximumBytes = 50_000_000
    public static let maximumPixels = 64_000_000

    private static let prefix = "cafecito-drop-"
    private static let suffix = ".png"
    private static let stampLength = 16

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    public static func fileName(date: Date, id: UUID) -> String {
        let parts = utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let stamp = String(
            format: "%04ld%02ld%02ldT%02ld%02ld%02ldZ",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0,
            parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0,
        )
        return "\(prefix)\(stamp)-\(id.uuidString)\(suffix)"
    }

    public static func isOwned(_ name: String) -> Bool {
        guard name.hasPrefix(prefix), name.hasSuffix(suffix) else { return false }
        let body = name.dropFirst(prefix.count).dropLast(suffix.count)
        guard body.count == stampLength + 1 + 36 else { return false }
        let stamp = String(body.prefix(stampLength))
        let rest = body.dropFirst(stampLength)
        guard rest.first == "-", let id = UUID(uuidString: String(rest.dropFirst())), id.uuidString == String(rest.dropFirst()) else { return false }
        guard let date = utc.date(from: DateComponents(
            year: Int(stamp.prefix(4)), month: Int(stamp.dropFirst(4).prefix(2)), day: Int(stamp.dropFirst(6).prefix(2)),
            hour: Int(stamp.dropFirst(9).prefix(2)), minute: Int(stamp.dropFirst(11).prefix(2)), second: Int(stamp.dropFirst(13).prefix(2)),
        )) else { return false }
        return stamp.hasSuffix("Z") && stamp.dropFirst(8).first == "T" && fileName(date: date, id: id) == name
    }

    // A file goes when it is older than 24 hours OR is not among the newest 50, so the folder stays small even after a burst of drops.
    // Only files with our own naming pattern are ever considered; everything else in the folder is left alone.
    public static func filesToDelete(_ files: [File], now: Date) -> [String] {
        let owned = files
            .filter { isOwned($0.name) }
            .sorted { $0.modified != $1.modified ? $0.modified > $1.modified : $0.name < $1.name }
        var doomed: [String] = []
        for (index, file) in owned.enumerated() where index >= maximumCount || now.timeIntervalSince(file.modified) > maximumAge {
            doomed.append(file.name)
        }
        return doomed.sorted()
    }

    public static func check(byteCount: Int) -> DroppedImageError? {
        byteCount > maximumBytes ? .tooLargeFile(bytes: byteCount) : nil
    }

    public static func check(width: Int, height: Int, maximumPixels: Int = DroppedImagePolicy.maximumPixels) -> DroppedImageError? {
        let (pixels, overflow) = width.multipliedReportingOverflow(by: height)
        return overflow || pixels > maximumPixels ? .tooLargeImage(width: width, height: height) : nil
    }
}
