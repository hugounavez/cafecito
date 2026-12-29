import Foundation

public enum CheckpointNaming {
    public static let namePrefix = "cafecito/checkpoint/"
    public static let refPrefix = "refs/tags/" + namePrefix
    public static let defaultLabel = "Checkpoint"
    public static let maxLabelLength = 100
    public static let maxSlugLength = 40
    public static let trailerKey = "Cafecito-Checkpoint"
    public static let branchKey = "Cafecito-Branch"
    public static let formatVersion = "1"

    public static func normalizedLabel(_ raw: String) -> String {
        let breaking: [Unicode.GeneralCategory] = [.control, .lineSeparator, .paragraphSeparator]
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            let category = scalar.properties.generalCategory
            if breaking.contains(category) || scalar.properties.isWhitespace {
                scalars.append(" ")
            } else if category != .format || scalar.value == 0x200C || scalar.value == 0x200D {
                scalars.append(scalar)
            }
        }
        let spaced = String(scalars)
        let collapsed = spaced.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        let capped = String(collapsed.prefix(maxLabelLength)).trimmingCharacters(in: .whitespaces)
        return capped.isEmpty ? defaultLabel : capped
    }

    public static func slug(_ label: String) -> String {
        let folded = label.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        var slug = ""
        for scalar in folded.unicodeScalars {
            if (48 ... 57).contains(scalar.value) || (97 ... 122).contains(scalar.value) {
                slug.unicodeScalars.append(scalar)
            } else if slug.last != "-" {
                slug.append("-")
            }
        }
        let capped = String(slug.prefix(maxSlugLength))
        return capped.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    public static func tagName(label: String, at date: Date, attempt: Int = 1) -> String {
        var name = namePrefix + timestamp(date)
        let slug = slug(label)
        if !slug.isEmpty { name += "-" + slug }
        if attempt > 1 { name += "-\(attempt)" }
        return name
    }

    public static let rollbackTagPrefix = "cafecito/before-rollback/"

    public static func rollbackTagName(at date: Date, attempt: Int = 1) -> String {
        rollbackTagPrefix + timestamp(date) + (attempt > 1 ? "-\(attempt)" : "")
    }

    public static func rollbackTagMessage(label: String) -> String {
        "Created before rolling back to \(label)"
    }

    public static func message(label: String, branch: String?) -> String {
        var lines = [label, "", "\(trailerKey): \(formatVersion)"]
        if let branch = branch?.trimmingCharacters(in: .whitespacesAndNewlines), !branch.isEmpty,
           !branch.unicodeScalars.contains(where: { $0.properties.generalCategory == .control })
        {
            lines.append("\(branchKey): \(branch)")
        }
        return lines.joined(separator: "\n")
    }

    private static func timestamp(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        func two(_ value: Int?) -> String { String(format: "%02d", value ?? 0) }
        return String(format: "%04d", parts.year ?? 0) + two(parts.month) + two(parts.day)
            + "-" + two(parts.hour) + two(parts.minute) + two(parts.second)
    }
}
