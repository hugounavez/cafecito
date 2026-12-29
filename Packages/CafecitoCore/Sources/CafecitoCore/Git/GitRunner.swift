import Foundation

public struct GitOutput: Equatable, Sendable {
    public let status: Int32
    public let standardOutput: String
    public let standardError: String
    public let standardOutputData: Data

    public init(status: Int32, standardOutput: String, standardError: String, standardOutputData: Data? = nil) {
        self.status = status
        self.standardOutput = standardOutput
        self.standardError = standardError
        self.standardOutputData = standardOutputData ?? Data(standardOutput.utf8)
    }
}

public protocol GitRunner: Sendable {
    func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput
}
