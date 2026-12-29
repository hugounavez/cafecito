import CafecitoCore
import Darwin
import Foundation

enum ConflictWorkingTree {
    static func read(_ path: GitPath, in top: URL, limit: Int) -> ConflictContent {
        let components = path.bytes.split(separator: 47, omittingEmptySubsequences: false)
        guard !components.isEmpty, !path.bytes.contains(0),
              components.allSatisfy({ !$0.isEmpty && $0 != [46] && $0 != [46, 46] })
        else { return .unreadable("outside the repository") }

        var directory = open(top.resolvingSymlinksInPath().path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard directory >= 0 else { return .unreadable(String(cString: strerror(errno))) }
        defer { close(directory) }

        for component in components.dropLast() {
            let name = component.map { CChar(bitPattern: $0) } + [0]
            let next = openat(directory, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard next >= 0 else {
                switch errno {
                case ENOENT: return .absent
                case ELOOP, ENOTDIR:
                    // macOS reports a symlinked parent as ENOTDIR; tell it from a plain file.
                    var info = stat()
                    let isLink = fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) == 0 && info.st_mode & S_IFMT == S_IFLNK
                    return isLink ? .unreadable("outside the repository") : .absent
                default: return .unreadable(String(cString: strerror(errno)))
                }
            }
            close(directory)
            directory = next
        }

        let name = components[components.count - 1].map { CChar(bitPattern: $0) } + [0]
        return name.withUnsafeBufferPointer { pointer in
            guard let filename = pointer.baseAddress else { return .unreadable("invalid path") }
            var info = stat()
            guard fstatat(directory, filename, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
                return errno == ENOENT ? .absent : .unreadable(String(cString: strerror(errno)))
            }
            if info.st_mode & S_IFMT == S_IFLNK {
                var buffer = [UInt8](repeating: 0, count: Int(PATH_MAX) + 1)
                let count = buffer.withUnsafeMutableBytes { readlinkat(directory, filename, $0.baseAddress, $0.count) }
                guard count >= 0 else { return .unreadable(String(cString: strerror(errno))) }
                return .symlink(target: String(decoding: buffer.prefix(count), as: UTF8.self))
            }
            if info.st_mode & S_IFMT == S_IFDIR { return .unreadable("a folder (or submodule)") }
            guard info.st_mode & S_IFMT == S_IFREG else { return .unreadable("not a regular file") }
            let fd = openat(directory, filename, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            guard fd >= 0 else {
                return errno == ENOENT ? .absent : .unreadable(String(cString: strerror(errno)))
            }
            defer { close(fd) }
            guard fstat(fd, &info) == 0 else { return .unreadable(String(cString: strerror(errno))) }
            guard info.st_mode & S_IFMT == S_IFREG else { return .unreadable("not a regular file") }
            guard info.st_size <= limit else { return .tooLarge(size: Int(info.st_size)) }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 8192)
            while true {
                let requested = min(buffer.count, limit - data.count == 0 ? 1 : limit - data.count)
                let count = buffer.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, requested) }
                if count == 0 { return ConflictContentClassifier.classify(data) }
                if count < 0 {
                    if errno == EINTR { continue }
                    return .unreadable(String(cString: strerror(errno)))
                }
                guard count <= limit - data.count else {
                    return .tooLarge(size: max(Int(info.st_size), data.count + count))
                }
                data.append(contentsOf: buffer.prefix(count))
            }
        }
    }
}
