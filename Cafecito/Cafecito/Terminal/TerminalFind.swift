import CafecitoCore
import SwiftTerm
import SwiftUI

@MainActor
@Observable
final class TerminalFind {
    @ObservationIgnored private weak var view: LocalProcessTerminalView?
    var query = ""
    private(set) var isVisible = false
    private(set) var status = ""
    private(set) var focusRequests = 0
    private(set) var wantsFocus = false

    init(view: LocalProcessTerminalView) {
        self.view = view
    }

    func show() {
        isVisible = true
        wantsFocus = true
        focusRequests += 1
        refreshStatus()
    }

    func focusHandled() {
        wantsFocus = false
    }

    func close() {
        isVisible = false
        guard let view else { return }
        view.window?.makeFirstResponder(view)
    }

    func queryChanged() {
        view?.clearSearch()
        if FindQuery.normalized(query) == nil {
            status = ""
        } else {
            next()
        }
    }

    func next() {
        search(forward: true)
    }

    func previous() {
        search(forward: false)
    }

    func step(forward: Bool) {
        switch FindShortcutAction.forStep(hasQuery: FindQuery.normalized(query) != nil) {
        case .showBar:
            show()
        case .step:
            search(forward: forward)
        }
    }

    private func search(forward: Bool) {
        guard let query = FindQuery.normalized(query) else {
            view?.clearSearch()
            status = ""
            return
        }
        guard let view else { return }
        let options = SearchOptions()
        if forward {
            view.findNext(query, options: options)
        } else {
            view.findPrevious(query, options: options)
        }
        refreshStatus()
    }

    private func refreshStatus() {
        guard let view, let query = FindQuery.normalized(query) else { return }
        let options = SearchOptions()
        let summary = view.searchMatchSummary(
            query,
            options: options,
            limit: FindStatus.matchLimit,
        )
        status = FindStatus.text(query: query, index: summary.index, total: summary.total)
    }
}
