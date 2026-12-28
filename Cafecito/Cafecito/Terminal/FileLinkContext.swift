import CafecitoCore
import SwiftUI

struct FileLinkContext {
    enum Repository {
        case loading
        case found(String)
        case none
    }

    let resolver: FileLinkResolver
    let tabDirectory: String?
    let repository: Repository
    let openDiff: (GitPath) -> Void

    func link(for path: String) -> ChangedFileLink? {
        switch repository {
        case .loading: nil
        case .found(let top): resolver.link(for: path, tabDirectory: tabDirectory, repositoryTop: top)
        case .none: resolver.link(for: path, tabDirectory: tabDirectory, repositoryTop: nil)
        }
    }
}

struct FilePathRow: View {
    let path: EventInspection.FilePath
    let fileLinks: FileLinkContext

    var body: some View {
        let link = fileLinks.link(for: path.raw)
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: path.display)
                .font(.body.monospaced())
                .textSelection(.enabled)
                .help(link?.tooltip ?? "")
            if case let .inRepository(gitPath, name) = link {
                Button {
                    fileLinks.openDiff(gitPath)
                } label: {
                    Image(systemName: "plus.forwardslash.minus")
                }
                .buttonStyle(.borderless)
                .help("Open diff")
                .accessibilityLabel("Open diff for \(EventInspection.visible(name))")
            }
        }
    }
}
