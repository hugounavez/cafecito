import CafecitoCore
import CafecitoData
import SwiftUI

struct CaptureSettingsView: View {
    @Bindable var settings: CaptureSettings
    @Bindable var retention: DataRetention
    var notifier: AttentionNotifier
    @State private var isConfirmingClear = false
    @AppStorage(ClaudeWrapperSetting.key) private var wrapsClaude = ClaudeWrapperSetting.defaultValue
    var skill = ReporterSkill()
    @State private var skillResult: Result<String, any Error>?
    var plugin = ReporterPlugin.bundled()
    @State private var report: ReportPresentation?
    private var script: URL? {
        guard let script = Bundle.main.resourceURL?.appending(path: "claude-code/hooks/record.py"),
              FileManager.default.fileExists(atPath: script.path)
        else { return nil }
        return script
    }
    var recorderSelfTest = RecorderSelfTest()
    @State private var selfTest: SelfTestState = .idle

    var body: some View {
        Form {
            Section {
                Toggle("Start claude with activity capture", isOn: $wrapsClaude)
            } footer: {
                Text("Typing claude in a tab then runs it with the Cafecito plugin. Applies to tabs opened after the change. To run claude without the plugin once, type command claude.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Picker("Default capture", selection: $settings.defaultMode) {
                    ForEach(CaptureMode.allCases, id: \.self) { mode in
                        Text(mode.title)
                            .tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)
            } footer: {
                Text("\(explanation) Changes apply to open tabs from the next event. What was already captured stays on this Mac.")
                    .foregroundStyle(.secondary)
            }
            if settings.overridingTabCount > 0 {
                Text("Open tabs with their own setting, which keep it: \(settings.overridingTabCount)")
            }
            ForEach(settings.failures) { failure in
                Label(failure.message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            Section {
                Picker("Delete data of closed tabs", selection: $retention.selectedPeriod) {
                    ForEach(RetentionPeriod.allCases, id: \.self) { period in
                        Text(period.title)
                            .tag(period)
                    }
                }
                Button("Clear All Data…", role: .destructive) {
                    isConfirmingClear = true
                }
                if let message = retention.failure {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
            } footer: {
                Text("The age counts from the last activity of a tab, and data that is already older is deleted as soon as you choose. Clear All also deletes what open tabs have recorded so far. Capture settings are not changed.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Notify when a tab needs attention", isOn: Binding(
                    get: { notifier.isEnabled },
                    set: { enabled in Task { await notifier.setEnabled(enabled) } },
                ))
                if notifier.isBlocked {
                    Label(AttentionNotifier.blockedMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button("Open Notification Settings…", action: openSystemNotificationSettings)
                }
                if let message = notifier.failure {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
            } footer: {
                Text("Off by default. Notifications say only that a tab needs attention and never include prompts, commands, paths or branch names. They fire for permission requests, waiting prompts, finished turns and failed tools, are rate limited, and are skipped while you look at that tab.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Button("Show What Is Captured…", action: showReport)
            } footer: {
                Text("The exact hooks, the command line to start claude, every captured field and how long it is kept.")
                    .foregroundStyle(.secondary)
            }
            Section {
                HStack {
                    Button("Test Recorder", action: runSelfTest)
                        .disabled(selfTest == .running)
                    if selfTest == .running {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel("Testing the recorder script")
                    }
                }
                if case let .finished(result) = selfTest {
                    Label(result.message, systemImage: result.isPassed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(result.isPassed ? .green : .orange)
                        .textSelection(.enabled)
                }
            } footer: {
                Text("Runs the Python recorder hook (record.py) of this app once against a temporary file and reads the event back, then deletes the file. It writes nothing into any tab and cannot show that claude runs its hooks.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Button("Show Reporter Skill…") {
                    skillResult = Result(catching: skill.text)
                }
            } footer: {
                Text("The plugin includes a skill that only reports session state. Its full text is shown as shipped.")
                    .foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: Binding(get: { skillResult != nil }, set: { if !$0 { skillResult = nil } })) {
            if let skillResult {
                ReporterSkillView(result: skillResult)
            }
        }
        .sheet(item: $report) { presentation in
            CaptureReportView(result: presentation.result)
        }
        .onAppear(perform: retention.reload)
        .task { await notifier.refreshAuthorization() }
        .confirmationDialog("Delete all captured data?", isPresented: $isConfirmingClear) {
            Button("Clear All Data", role: .destructive, action: retention.clearAll)
        } message: {
            Text("This deletes the recorded activity of every tab, including open tabs and other Cafecito windows. It cannot be undone.")
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func runSelfTest() {
        selfTest = .running
        Task {
            let path = await LoginShellPath().path(
                shell: TerminalSession.shell,
                fallback: LoginShellPath.fallback,
            )
            selfTest = .finished(await recorderSelfTest.run(script: script, path: path))
        }
    }

    private func openSystemNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    private func showReport() {
        report = ReportPresentation(result: Result { try CaptureReport(plugin: plugin, retention: retention.selectedPeriod).text })
    }

    private var explanation: String {
        switch settings.defaultMode {
        case .full: "Records events plus the text of prompts, commands, file paths and errors."
        case .metadataOnly: "Records events, tool names and timings, without prompt, command, path or error text."
        case .off: "Records nothing, and tab status does not update."
        }
    }
}

private struct ReportPresentation: Identifiable {
    let id = UUID()
    let result: Result<String, any Error>
}

private enum SelfTestState: Equatable {
    case idle
    case running
    case finished(SelfTestResult)
}
