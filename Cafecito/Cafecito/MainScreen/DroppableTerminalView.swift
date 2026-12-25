import AppKit
import CafecitoCore
import CafecitoData
import SwiftTerm

final class DroppableTerminalView: LocalProcessTerminalView {
    var imageStore: DroppedImageStore?
    var onImageDropFailure: ((String) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .png, .tiff])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL, .png, .tiff])
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        accepts(sender) ? .copy : []
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        accepts(sender) ? .copy : []
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let paths = ShellQuoting.filePaths(from: fileURLs(from: sender))
        if !paths.isEmpty {
            pasteText(ShellQuoting.quoteAll(paths))
            window?.makeFirstResponder(self)
            return true
        }
        guard let data = imageData(from: sender) else { return false }
        saveAndPaste(data)
        return true
    }

    private func saveAndPaste(_ data: Data) {
        guard let store = imageStore else {
            onImageDropFailure?("Image drops are not available.")
            return
        }
        let onFailure = onImageDropFailure
        Task { @MainActor [weak self] in
            let result = await Task.detached {
                do throws(DroppedImageError) {
                    return Result<URL, DroppedImageError>.success(try store.save(data))
                } catch {
                    return .failure(error)
                }
            }.value
            switch result {
            case let .success(url):
                self?.pasteText(ShellQuoting.quote(url.path))
                self?.window?.makeFirstResponder(self)
            case let .failure(error):
                onFailure?(error.localizedDescription)
            }
        }
    }

    private func accepts(_ sender: any NSDraggingInfo) -> Bool {
        !fileURLs(from: sender).isEmpty || sender.draggingPasteboard.availableType(from: [.png, .tiff]) != nil
    }

    private func fileURLs(from sender: any NSDraggingInfo) -> [URL] {
        sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true],
        ) as? [URL] ?? []
    }

    private func imageData(from sender: any NSDraggingInfo) -> Data? {
        let pasteboard = sender.draggingPasteboard
        return pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff)
    }
}
