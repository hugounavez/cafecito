import Foundation

public struct GitOutput: Equatable, Sendable {
    public let status: Int32
    public let standardOutput: String
    public let standardError: String

    public init(status: Int32, standardOutput: String, standardError: String) {
        self.status = status
        self.standardOutput = standardOutput
        self.standardError = standardError
    }
}

public protocol GitRunner: Sendable {
    func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput
}
