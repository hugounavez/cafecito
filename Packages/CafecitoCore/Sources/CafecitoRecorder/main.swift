import CafecitoCore
import CafecitoData
import Foundation

func report(_ message: String) {
    try? FileHandle.standardError.write(contentsOf: Data("CafecitoRecorder: \(message)\n".utf8))
}

func record() -> Int32 {
    let payload = (try? FileHandle.standardInput.readToEnd()) ?? Data()
    let environment = ProcessInfo.processInfo.environment
    guard let path = environment[ActivityFiles.environmentKey], !path.isEmpty else { return 0 }
    guard CommandLine.arguments.count == 2 else {
        report("expected one event kind")
        return 0
    }
    let captureMode: CaptureMode
    do {
        captureMode = try CaptureModeFiles().read(for: URL(filePath: path))
    } catch {
        report("cannot read the capture mode, nothing recorded: \(error.localizedDescription)")
        return 1
    }
    guard let record = HookRecord.make(
        kind: ActivityEvent.Kind(name: CommandLine.arguments[1]),
        payload: payload,
        captureMode: captureMode,
        timestamp: .now,
    ) else { return 0 }
    if !record.isPayloadReadable {
        report("the hook payload is not readable, recording the event without it")
    }
    do {
        let line = try EventCodec.standard.line(for: record.event)
        try EventFileWriter(path: path).append(line)
    } catch {
        report("cannot write the event: \(error)")
        return 1
    }
    return 0
}

exit(record())
