public enum MergeMessage {
    public static func incomingName(from message: String) -> String? {
        guard let line = message.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).first else { return nil }
        for prefix in ["Merge branch '", "Merge remote-tracking branch '", "Merge tag '", "Merge commit '"] where line.hasPrefix(prefix) {
            let name = line.dropFirst(prefix.count)
            guard let end = name.firstIndex(of: "'"), end != name.startIndex else { return nil }
            return String(name[..<end])
        }
        return nil
    }
}
