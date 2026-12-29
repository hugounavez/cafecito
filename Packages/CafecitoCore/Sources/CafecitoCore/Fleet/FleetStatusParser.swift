import Foundation

public struct FleetStatus: Equatable, Sendable {
    public let dirty: DirtyCounts
    public let tracking: Tracking?

    /// Input is `git status --porcelain=v1 -z --branch`; the first NUL record is "## branch...upstream [ahead N, behind M]".
    public static func parse(_ data: Data) -> FleetStatus {
        var rest = data[...]
        var tracking: Tracking?
        if rest.starts(with: Array("## ".utf8)) {
            let end = rest.firstIndex(of: 0) ?? rest.endIndex
            tracking = trackingInfo(in: String(decoding: rest[rest.startIndex ..< end], as: UTF8.self))
            rest = rest[min(end + 1, rest.endIndex)...]
        }
        return FleetStatus(dirty: DirtyCounts(entries: StatusParser.parse(Data(rest))), tracking: tracking)
    }

    /// No upstream, or an upstream that is gone, gives nil.
    static func trackingInfo(in header: String) -> Tracking? {
        guard let dots = header.range(of: "...") else { return nil }
        let upstream = header[dots.upperBound...]
        guard let open = upstream.lastIndex(of: "["), upstream.last == "]" else { return Tracking(ahead: 0, behind: 0) }
        var ahead = 0
        var behind = 0
        for part in upstream[upstream.index(after: open) ..< upstream.index(before: upstream.endIndex)].split(separator: ",") {
            let words = part.split(separator: " ")
            guard words.count == 2, let count = Int(words[1]) else { return nil }
            if words[0] == "ahead" { ahead = count } else if words[0] == "behind" { behind = count }
        }
        return Tracking(ahead: ahead, behind: behind)
    }
}
