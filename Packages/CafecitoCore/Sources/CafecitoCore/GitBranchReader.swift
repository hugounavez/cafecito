import Foundation

public protocol GitBranchReader: Sendable {
    func head(forDirectory directory: URL) -> GitHead?
}
