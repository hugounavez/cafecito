import Darwin
import Foundation

final class TabLock: Sendable {
    private let descriptor: Int32

    private init(descriptor: Int32) {
        self.descriptor = descriptor
    }

    deinit {
        close(descriptor)
    }

    static func holding(_ url: URL) throws -> TabLock {
        while true {
            let descriptor = open(url.path, O_RDONLY | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0o600)
            guard descriptor >= 0 else { throw posixError() }
            var info = stat()
            guard flock(descriptor, LOCK_SH) == 0, fstat(descriptor, &info) == 0 else {
                let error = posixError()
                close(descriptor)
                throw error
            }
            if info.st_nlink > 0 {
                return TabLock(descriptor: descriptor)
            }
            close(descriptor)
        }
    }

    static func claim(_ name: String, in directory: Int32) -> TabClaim {
        let descriptor = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            return errno == ENOENT ? .closed(nil) : .unknown(posixError())
        }
        let claim = TabLock(descriptor: descriptor)
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            return errno == EWOULDBLOCK ? .live : .unknown(posixError())
        }
        return .closed(claim)
    }
}

enum TabClaim {
    case closed(TabLock?)
    case live
    case unknown(Error)
}

func posixError() -> POSIXError {
    POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
}
