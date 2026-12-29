import CafecitoCore
import Foundation
import System

public struct FileGitBranchReader: GitBranchReader {
    private static let sizeLimit = 4096

    public init() {}

    public func head(forDirectory directory: URL) -> GitHead? {
        var path = FilePath(directory.path(percentEncoded: false))
        guard path.isAbsolute else { return nil }
        repeat {
            let dotGit = path.appending(".git")
            var info = stat()
            if stat(dotGit.string, &info) == 0 {
                return head(dotGit: dotGit, isDirectory: info.st_mode & S_IFMT == S_IFDIR, in: path)
            }
            if errno != ENOENT, errno != ENOTDIR {
                return .unreadable(reason: String(cString: strerror(errno)))
            }
        } while path.removeLastComponent()
        return nil
    }

    private func head(dotGit: FilePath, isDirectory: Bool, in directory: FilePath) -> GitHead {
        do {
            let gitDirectory = isDirectory ? dotGit : try linkedDirectory(dotGit, in: directory)
            return try GitHead(headFile: read(gitDirectory.appending("HEAD"), followingLinks: false))
        } catch let error as Errno {
            return .unreadable(reason: error.description)
        } catch {
            return .unreadable(reason: error.localizedDescription)
        }
    }

    private func linkedDirectory(_ dotGit: FilePath, in directory: FilePath) throws -> FilePath {
        let prefix = "gitdir: "
        let contents = try read(dotGit, followingLinks: true).trimmingCharacters(in: .newlines)
        guard contents.hasPrefix(prefix) else { throw CocoaError(.fileReadCorruptFile) }
        return directory.pushing(FilePath(String(contents.dropFirst(prefix.count))))
    }

    private func read(_ path: FilePath, followingLinks: Bool) throws -> String {
        var options: FileDescriptor.OpenOptions = [.nonBlocking, .closeOnExec]
        if !followingLinks {
            options.insert(.noFollow)
        }
        let descriptor = try FileDescriptor.open(path, .readOnly, options: options).rawValue
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              let data = try handle.read(upToCount: Self.sizeLimit), data.count < Self.sizeLimit,
              let text = String(data: data, encoding: .utf8)
        else { throw CocoaError(.fileReadCorruptFile) }
        return text
    }
}
