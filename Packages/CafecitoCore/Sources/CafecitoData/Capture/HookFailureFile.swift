import CafecitoCore
import Darwin
import Foundation

public struct HookFailureFile: Sendable {
    public init() {}

    public func read(for eventFile: URL) -> String? {
        let url = eventFile.deletingPathExtension().appendingPathExtension(TabFile.Kind.failure.rawValue)
        do {
            let descriptor = open(url.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
            guard descriptor >= 0 else {
                if errno == ENOENT || errno == ENOTDIR { return nil }
                throw posixError()
            }
            defer { close(descriptor) }

            var info = stat()
            guard fstat(descriptor, &info) == 0 else { throw posixError() }
            guard info.st_mode & S_IFMT == S_IFREG else {
                return "Could not read the hook failure file: Not a regular file"
            }

            var bytes = [UInt8](repeating: 0, count: 512)
            let count = Darwin.read(descriptor, &bytes, bytes.count)
            guard count >= 0 else { throw posixError() }
            let text = String(decoding: bytes.prefix(count), as: UTF8.self)
            let line = text.prefix { !$0.isNewline }.trimmingCharacters(in: .whitespacesAndNewlines)
            return line.isEmpty ? nil : String(line.prefix(300))
        } catch {
            return "Could not read the hook failure file: \(error.localizedDescription)"
        }
    }
}
