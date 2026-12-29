public enum SelfTestResult: Sendable, Equatable {
    public enum Failure: Sendable, Equatable {
        case scriptMissing
        case pythonMissing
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
            "The recorder script wrote a test event and Cafecito read it back. This does not show that claude runs its hooks."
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
        case .scriptMissing:
            "The recorder script is missing from the app."
        case .pythonMissing:
            "python3 was not found, so the recorder script cannot run. Install the Xcode command line tools or python3."
        case let .couldNotPrepare(reason):
            "The test could not set up its temporary files: \(reason)"
        case let .couldNotStart(reason):
            "The recorder script could not be started: \(reason)"
        case let .exited(status, message):
            message.isEmpty
                ? "The recorder script exited with status \(status) and wrote no explanation."
                : "The recorder script exited with status \(status): \(message)"
        case .timedOut:
            "The recorder script did not finish in time and was stopped."
        case .noEventWritten:
            "The recorder script finished without error but no event could be read back from the test file."
        case .unexpectedEvent:
            "The recorder script wrote an event that is not the one the test sent."
        }
    }
}
