/// Git paths are arbitrary bytes. Keep them for round trips to Git; display is for showing only.
public struct GitPath: Hashable, Sendable {
    public let bytes: [UInt8]

    public init(bytes: [UInt8]) { self.bytes = bytes }
    public init(_ string: String) { bytes = Array(string.utf8) }

    public init?(quoted text: String) {
        let bytes = Array(text.utf8)
        guard bytes.first == 34, let path = Self.decode(bytes[...]) else { return nil }
        self = path
    }

    public var display: String { String(decoding: bytes, as: UTF8.self) }
    public var isValidUTF8: Bool { String(validating: bytes, as: UTF8.self) != nil }

    static func decode(_ bytes: ArraySlice<UInt8>) -> GitPath? {
        guard let (path, rest) = readToken(bytes), rest.isEmpty else { return nil }
        return path
    }

    static func readToken(_ bytes: ArraySlice<UInt8>) -> (GitPath, ArraySlice<UInt8>)? {
        guard bytes.first == 34 else {
            guard !bytes.contains(34) else { return nil }
            return (GitPath(bytes: Array(bytes)), bytes.suffix(0))
        }
        var rest = bytes.dropFirst()
        var result: [UInt8] = []
        let escapes: [UInt8: UInt8] = [97: 7, 98: 8, 102: 12, 110: 10, 114: 13, 116: 9, 118: 11, 92: 92, 34: 34]
        while let byte = rest.popFirst() {
            if byte == 34 { return (GitPath(bytes: result), rest) }
            if byte != 92 {
                result.append(byte)
                continue
            }
            guard let escape = rest.popFirst() else { return nil }
            if let decoded = escapes[escape] {
                result.append(decoded)
            } else if (48 ... 55).contains(escape) {
                var value = Int(escape - 48)
                for _ in 0 ..< 2 {
                    guard let digit = rest.popFirst(), (48 ... 55).contains(digit) else { return nil }
                    value = value * 8 + Int(digit - 48)
                }
                guard value != 0, let decoded = UInt8(exactly: value) else { return nil }
                result.append(decoded)
            } else {
                return nil
            }
        }
        return nil
    }
}
