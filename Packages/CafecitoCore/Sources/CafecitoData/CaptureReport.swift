import CafecitoCore
import Foundation

public struct CaptureReport: Sendable, Equatable {
    public let text: String

    public init(plugin: ReporterPlugin, retention: RetentionPeriod, directory: URL = ActivityFiles.standardDirectory) throws {
        let hooks = try plugin.hooks()
        text = [
            Self.commandSection(plugin),
            Self.hookSection(hooks),
            Self.fieldSection(),
            Self.modeSection(),
            Self.retentionSection(retention, directory: directory),
        ].joined(separator: "\n\n")
    }

    private static func commandSection(_ plugin: ReporterPlugin) -> String {
        var lines = ["COMMAND LINE", "  \(plugin.commandLine())"]
        if plugin.directory == nil {
            lines.append("  This copy of Cafecito has no plugin folder. Replace <integrations/claude-code> with the path of that folder in the Cafecito source.")
        }
        if plugin.runsFromBuildFolder {
            lines.append("  This Cafecito runs from a build folder. The path above changes when the app is rebuilt or cleaned, so run the command again from the current report.")
        }
        lines.append("  Cafecito does not start claude for you. Run this command in a Cafecito tab.")
        lines.append("  Each tab sets these variables, and the hooks do nothing without them:")
        lines.append("    \(ActivityFiles.environmentKey): the file this tab's events are written to")
        lines.append("    \(ActivityFiles.recorderEnvironmentKey): the program the hooks run to write an event")
        return lines.joined(separator: "\n")
    }

    private static func hookSection(_ hooks: [ReporterPlugin.Hook]) -> String {
        var lines = ["HOOKS (\(hooks.count), read from the hooks.json of the plugin)"]
        for hook in hooks {
            lines.append("  \(hook.event)")
            if let matcher = hook.matcher { lines.append("    only when: \(matcher)") }
            lines.append("    command: \(hook.command)")
            if let timeout = hook.timeoutSeconds { lines.append("    time limit: \(timeout) s") }
            if let kind = hook.recordedKind { lines.append("    records: \(kind)") }
        }
        return lines.joined(separator: "\n")
    }

    private static func fieldSection() -> String {
        var lines = ["CAPTURED FIELDS (\(CapturedField.all.count))"]
        for field in CapturedField.all {
            lines.append("  \(field.key) (\(field.availability.label))")
            lines.append("    \(field.summary)")
        }
        lines.append("  Each text field is cut to \(ActivityEvent.Detail.textLimit) characters.")
        return lines.joined(separator: "\n")
    }

    private static func modeSection() -> String {
        var lines = ["CAPTURE MODES"]
        for mode in CaptureMode.allCases {
            let keys = CapturedField.all.filter { $0.isRecorded(in: mode) }.map(\.key)
            lines.append("  \(mode.title): \(keys.isEmpty ? "records nothing" : "\(keys.count) fields")")
        }
        return lines.joined(separator: "\n")
    }

    private static func retentionSection(_ retention: RetentionPeriod, directory: URL) -> String {
        var lines = ["FILES AND RETENTION"]
        for kind in TabFile.Kind.allCases {
            lines.append("  <tab id>.\(kind.rawValue)")
            lines.append("    \(kind.purpose)")
        }
        lines.append("  Files are in \(directory.path) and readable only by you.")
        if retention.maximumAge == nil {
            lines.append("  Files of closed tabs are never deleted automatically.")
        } else {
            lines.append("  Files of closed tabs are deleted \(retention.title.lowercased()) without activity.")
        }
        lines.append("  Files of open tabs are deleted only by Clear All Data.")
        return lines.joined(separator: "\n")
    }
}
