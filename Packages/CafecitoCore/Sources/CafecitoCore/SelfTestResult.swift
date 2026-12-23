public enum SelfTestResult: Sendable, Equatable {
    public enum Failure: Sendable, Equatable {
        case recorderMissing
        case recorderNotExecutable
        case couldNotPrepare(String)
        case couldNotStart(String)
        case exited(status: Int32, message: String)
        case timedOut
        case noEventWritten
        case unexpectedEvent
    }

    case passed
    case failed(Failure)

    public var message: String {
        switch self {
        case .passed:
            "The recorder wrote a test event and Cafecito read it back. This does not show that claude runs its hooks."
        case let .failed(failure):
            failure.message
        }
    }

    public var isPassed: Bool {
        self == .passed
    }
}

public extension SelfTestResult.Failure {
    var message: String {
        switch self {
        case .recorderMissing:
            "The recorder program is missing from the app."
        case .recorderNotExecutable:
            "The recorder program is in the app but cannot be run."
        case let .couldNotPrepare(reason):
            "The test could not set up its temporary files: \(reason)"
        case let .couldNotStart(reason):
            "The recorder could not be started: \(reason)"
        case let .exited(status, message):
            message.isEmpty
                ? "The recorder exited with status \(status) and wrote no explanation."
                : "The recorder exited with status \(status): \(message)"
        case .timedOut:
            "The recorder did not finish in time and was stopped."
        case .noEventWritten:
            "The recorder finished without error but no event could be read back from the test file."
        case .unexpectedEvent:
            "The recorder wrote an event that is not the one the test sent."
        }
    }
}
