import CafecitoCore
import Darwin
import Foundation

struct EventDirectory {
    let url: URL
    let fileManager: FileManager

    func delete(_ rule: DeletionRule, onlyTab only: UUID? = nil, now: Date) throws -> [String] {
        let directory = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard directory >= 0 else {
            if errno == ENOENT { return [] }
            throw posixError()
        }
        defer { close(directory) }

        var tabs: [UUID: [TabFile.Kind: Date]] = [:]
        var failures: [String] = []
        for name in try fileManager.contentsOfDirectory(atPath: url.path) {
            guard let file = TabFile(name: name), only == nil || file.tab == only else { continue }
            var info = stat()
            guard fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
                if errno != ENOENT {
                    failures.append("\(name): \(posixError().localizedDescription)")
                }
                continue
            }
            guard info.st_mode & S_IFMT == S_IFREG else { continue }
            let modified = TimeInterval(info.st_mtimespec.tv_sec)
            tabs[file.tab, default: [:]][file.kind] = Date(timeIntervalSince1970: modified)
        }

        for (tab, files) in tabs {
            failures += delete(rule, tab: tab, files: files, in: directory, now: now)
        }
        return failures.sorted()
    }

    private func delete(
        _ rule: DeletionRule,
        tab: UUID,
        files: [TabFile.Kind: Date],
        in directory: Int32,
        now: Date,
    ) -> [String] {
        var failures: [String] = []
        let lockName = TabFile(tab: tab, kind: .lock).name
        let claim = TabLock.claim(lockName, in: directory)
        let isLive: Bool
        switch claim {
        case .closed:
            isLive = false
        case .live:
            isLive = true
        case let .unknown(error):
            isLive = true
            failures.append("\(lockName): \(error.localizedDescription)")
        }
        let kinds = rule.kinds(
            toDeleteFrom: Set(files.keys),
            isLive: isLive,
            lastModified: files.values.max() ?? now,
            now: now,
        )
        withExtendedLifetime(claim) {
            for kind in kinds {
                let name = TabFile(tab: tab, kind: kind).name
                if unlinkat(directory, name, 0) != 0, errno != ENOENT {
                    failures.append("\(name): \(posixError().localizedDescription)")
                }
            }
        }
        return failures
    }
}
