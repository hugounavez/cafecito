import CafecitoCore
import CafecitoData
import SwiftTerm
import SwiftUI

struct ContentView: View {
    private let activityFiles: ActivityFiles
    private let captureSettings: CaptureSettings
    @AppStorage("fontSize") private var fontSize = 13.0
    @State private var selection: TerminalSession.ID?
    @State private var sessions: [TerminalSession] = []

    init(captureSettings: CaptureSettings, activityFiles: ActivityFiles = ActivityFiles()) {
        self.activityFiles = activityFiles
        self.captureSettings = captureSettings
    }

    var body: some View {
        NavigationSplitView {
            List(
                sessions,
                selection: $selection,
            ) { session in
                SessionRow(session: session)
            }
            .toolbar {
                Button(
                    "New Tab",
                    systemImage: "plus",
                    action: addSession,
                )
            }
        } detail: {
            if let session = sessions.first(where: { $0.id == selection }) {
                VStack(spacing: 0) {
                    if let message = session.activity.captureState.failureMessage {
                        CaptureFailureBanner(message: message, retry: session.activity.retryCaptureMode)
                    }
                    TerminalPane(session: session)
                        .id(session.id)
                }
                .toolbar {
                    CaptureMenu(activity: session.activity)
                }
            } else {
                Text("Select a tab")
            }
        }
        .onAppear {
            if sessions.isEmpty {
                addSession()
            }
        }
    }

    private func addSession() {
        let session = TerminalSession(
            title: "tab \(sessions.count + 1)",
            fontSize: fontSize,
            activity: activityFiles.makeActivity(
                recorder: Bundle.main.url(forAuxiliaryExecutable: "CafecitoRecorder"),
                settings: captureSettings,
            ),
        )
        sessions.append(session)
        selection = session.id
    }
}

#Preview {
    ContentView(captureSettings: CaptureSettings())
}
