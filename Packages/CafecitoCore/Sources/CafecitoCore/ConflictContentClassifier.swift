import Foundation

public enum ConflictContentClassifier {
    public static let sizeLimit = 2 * 1024 * 1024

    public static func classify(_ data: Data) -> ConflictContent {
        if data.prefix(8192).contains(0) { return .binary(size: data.count) }
        let valid = String(validating: data, as: UTF8.self)
        let text = valid ?? String(decoding: data, as: UTF8.self)
        return .text(text, ConflictTextFlags(
            isLossy: valid == nil,
            usesCRLF: data.range(of: Data([13, 10])) != nil,
            endsWithNewline: data.last == 10,
        ))
    }
}
