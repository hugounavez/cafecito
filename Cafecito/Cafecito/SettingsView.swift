import CafecitoCore
import CafecitoData
import SwiftUI

struct SettingsView: View {
    @Bindable var retention: DataRetention
    var notifier: AttentionNotifier
    @State private var isConfirmingClear = false
    @AppStorage(TerminalSetting.folderKey) private var defaultFolder = ""
    @AppStorage(TerminalSetting.shellKey) private var shellPath = ""
    @AppStorage(ClaudeWrapperSetting.key) private var wrapsClaude = ClaudeWrapperSetting.defaultValue
    @State private var environmentRows: [EnvironmentRow] = []
    @State private var environmentNotice: String?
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
                HStack {
                    TextField("Default folder", text: $defaultFolder, prompt: Text("Home folder"))
                    Button("Choose…", action: chooseDirectory)
                }
                if let message = TerminalSetting.folderProblem(defaultFolder) {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                TextField("Shell", text: $shellPath, prompt: Text(TerminalSetting.resolveShell(configured: "").path))
                if let message = TerminalSetting.shellProblem(shellPath) {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                environmentEditor
            } header: {
                Text("Terminal")
            } footer: {
                Text("Leave these empty to use your home folder and login shell. Changes apply to new tabs. The claude wrapper only works with zsh. Rows that are rejected are kept here but not applied. Values are stored unencrypted in the app's preferences, so do not keep secrets here.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Start claude with activity capture", isOn: $wrapsClaude)
            } footer: {
                Text("Typing claude in a tab then runs it with the Cafecito plugin. Applies to tabs opened after the change. To run claude without the plugin once, type command claude. Cafecito records events, tool names, timings, and the text of prompts, commands, file paths and sub-agent results. The error output text of a failed tool is not recorded; for a failed shell command only its exit code is.")
                    .foregroundStyle(.secondary)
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
                Text("The age counts from the last activity of a tab, and data that is already older is deleted as soon as you choose. Clear All also deletes what open tabs have recorded so far.")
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
        .onAppear {
            retention.reload()
            let loaded = UserEnvironment.load(from: .standard)
            environmentRows = loaded.rows
            environmentNotice = loaded.notice
        }
        .onChange(of: environmentRows) { _, rows in
            environmentNotice = UserEnvironment.save(rows, to: .standard)
        }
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

    private var environmentEditor: some View {
        let problems = UserEnvironment.problems(in: environmentRows)
        return Group {
            Text("Environment variables")
            ForEach($environmentRows) { $row in
                HStack {
                    TextField("Name", text: $row.name)
                        .font(.system(.body, design: .monospaced))
                    Text("=")
                        .accessibilityHidden(true)
                    TextField("Value", text: $row.value)
                        .accessibilityLabel(row.name.isEmpty ? "Value" : "Value of \(row.name)")
                    Button {
                        let id = row.id
                        environmentRows.removeAll { $0.id == id }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .accessibilityLabel(row.name.isEmpty ? "Remove variable" : "Remove \(row.name)")
                }
                if let message = problems[row.id], !(row.name.isEmpty && row.value.isEmpty) {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            Button("Add Variable") {
                environmentRows.append(EnvironmentRow(name: "", value: ""))
            }
            if let message = environmentNotice {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        }
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.directoryURL = TerminalSetting.resolveFolder(configured: defaultFolder).directory
        if panel.runModal() == .OK, let url = panel.url {
            defaultFolder = url.path
        }
    }

    private func runSelfTest() {
        selfTest = .running
        Task {
            let path = await LoginShellPath().path(
                shell: TerminalSetting.resolveShell(configured: shellPath).path,
                fallback: LoginShellPath.fallback,
            )
            selfTest = await .finished(recorderSelfTest.run(script: script, path: path))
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
