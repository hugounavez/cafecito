public struct ConflictTextFlags: Equatable, Sendable {
    public let isLossy: Bool
    public let usesCRLF: Bool
    public let endsWithNewline: Bool

    public init(isLossy: Bool, usesCRLF: Bool, endsWithNewline: Bool) {
        self.isLossy = isLossy
        self.usesCRLF = usesCRLF
        self.endsWithNewline = endsWithNewline
    }
}
