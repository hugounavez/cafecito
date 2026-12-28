import CafecitoCore
import CafecitoData
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class WorktreeActionsStore {
    struct Report {
        let text: String
        var isFailure = false
        var createdPath: String?
    }

    struct PendingRemove: Identifiable {
        let id = UUID()
        let plan: WorktreeRemovePlan
        let confirmation: WorktreeRemoveConfirmation
        let snapshot: WorktreeRemoveSnapshot
        let folder: URL
    }

    struct PendingPrune: Identifiable {
        let id = UUID()
        let listing: WorktreePruneListing
        let confirmation: WorktreePruneConfirmation
        let folder: URL
    }

    // True only while a git write (or its read-only preparation) runs; typing in the sheet is never blocked.
    private(set) var isRunning = false
    private(set) var report: Report?
    var addInput = WorktreeAddInput(mode: .newBranch, destination: "")
    private(set) var addPlan: WorktreeAddPlan?
    private(set) var isCheckingAdd = false
    private(set) var addFailure: GitWriteFailure?
    private(set) var branches: [String] = []
    private(set) var pendingRemove: PendingRemove?
    private(set) var removeFailure: GitWriteFailure?
    private(set) var pendingPrune: PendingPrune?
    private(set) var pruneFailure: GitWriteFailure?
    var onChanged: () -> Void = {}

    private let service: WorktreeService
    @ObservationIgnored private var addTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0

    init(queue: RepositoryWriteQueue) {
        service = WorktreeService(git: GitService(runner: ProcessGitRunner(timeout: .seconds(120))), queue: queue)
    }

    func beginAdd(repositoryPath: String) {
        cancelAdd()
        addInput = WorktreeAddInput(
            mode: .newBranch,
            destination: WorktreeAddPlan.suggestedDestination(repositoryPath: repositoryPath, branch: ""),
        )
        addPlan = nil
        addFailure = nil
        branches = []
    }

    func cancelAdd() {
        guard !isRunning else { return }
        generation += 1
        addTask?.cancel()
        addTask = nil
        isCheckingAdd = false
    }

    func refreshAddPlan(folder: URL) {
        guard !isRunning else { return }
        generation += 1
        addTask?.cancel()
        addFailure = nil
        isCheckingAdd = true
        let input = addInput
        let generation = generation
        addTask = Task { [weak self, service] in
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch { return }
            guard let self, self.generation == generation else { return }
            guard !isRunning else {
                isCheckingAdd = false
                return
            }
            let result = await service.addFacts(input: input, folder: folder)
            guard self.generation == generation, !Task.isCancelled else { return }
                isCheckingAdd = false
            switch result {
            case .success(let facts):
                branches = facts.existingBranches.subtracting(facts.branchesCheckedOutElsewhere).sorted()
                addPlan = WorktreeAddPlan(input: input, facts: facts)
            case .failure(let failure):
                addPlan = nil
                addFailure = failure
            }
        }
    }

    func create(folder: URL) async -> String? {
        guard !isRunning, let plan = addPlan, plan.isReady, plan.input == addInput else { return nil }
        isRunning = true
        addFailure = nil
        defer { isRunning = false }
        let outcome = await service.add(plan: plan, folder: folder)
        if let failure = outcome.failure {
            addFailure = failure
            fail(failure.message)
            return nil
        }
        report = Report(text: outcome.message ?? "Worktree created.", createdPath: outcome.createdPath)
        onChanged()
        return outcome.createdPath
    }

    func requestRemove(entry: FleetEntry, folder: URL) async {
        let plan = WorktreeRemovePlan(entry: entry, isWriteRunning: isRunning)
        if let refusal = plan.refusal {
            fail(refusal.message)
            if !isRunning { onChanged() }
            return
        }
        isRunning = true
        removeFailure = nil
        defer { isRunning = false }
        switch await service.prepareRemove(entry: entry, folder: folder) {
        case .failure(let failure):
            fail(failure.message)
            onChanged()
        case .success(let snapshot):
            switch plan.confirmation(for: snapshot) {
            case .failure(let refusal):
                fail(refusal.message)
                onChanged()
            case .success(let confirmation):
                pendingRemove = PendingRemove(plan: plan, confirmation: confirmation, snapshot: snapshot, folder: folder)
            }
        }
    }

    func confirmRemove(typedName: String, liveTabs: [FleetTab]) async {
        guard !isRunning, let pending = pendingRemove,
              !pending.confirmation.requiresTypedName || pending.confirmation.accepts(typedName: typedName) else { return }
        // A tab may have been opened in this worktree while the dialog was up.
        let path = pending.plan.entry.path
        let tabs = FleetPlacement.attribute(tabs: liveTabs, to: [path])[path] ?? []
        if !tabs.isEmpty {
            removeFailure = .report(WorktreeRemoveRefusal.hasOpenTabs(titles: tabs.map(\.title)).message)
            return
        }
        isRunning = true
        removeFailure = nil
        defer {
            isRunning = false
            onChanged()
        }
        let outcome = await service.remove(
            plan: pending.plan, typedName: typedName, shown: pending.snapshot, folder: pending.folder,
        )
        if let failure = outcome.failure {
            fail(failure.message)
            // A partial result (registration or folder gone) makes the confirmation obsolete: keep only the banner.
            if outcome.stateChanged { pendingRemove = nil } else { removeFailure = failure }
        } else {
            report = Report(text: outcome.message ?? "Worktree removed.")
            pendingRemove = nil
        }
    }

    func cancelRemove() {
        guard !isRunning else { return }
        pendingRemove = nil
    }

    func requestPrune(folder: URL) async {
        guard !isRunning else { return }
        isRunning = true
        pruneFailure = nil
        defer { isRunning = false }
        switch await service.pruneListing(folder: folder) {
        case .failure(let failure):
            fail(failure.message)
            onChanged()
        case .success(let listing):
            let confirmation = WorktreePrunePlan.confirmation(for: listing)
            if listing.kind == .nothing {
                report = Report(text: confirmation.title + ". " + confirmation.message)
                onChanged()
            } else {
                pendingPrune = PendingPrune(listing: listing, confirmation: confirmation, folder: folder)
            }
        }
    }

    func confirmPrune() async {
        guard !isRunning, let pending = pendingPrune else { return }
        isRunning = true
        pruneFailure = nil
        defer {
            isRunning = false
            onChanged()
        }
        switch await service.prune(confirmed: pending.listing, folder: pending.folder) {
        case .failure(let failure):
            pruneFailure = failure
            fail(failure.message)
        case .success(let (_, summary)):
            report = Report(text: summary)
            pendingPrune = nil
        }
    }

    func cancelPrune() {
        guard !isRunning else { return }
        pendingPrune = nil
    }

    func dismissReport() { report = nil }

    private func fail(_ message: String) {
        report = Report(text: message, isFailure: true)
        AccessibilityNotification.Announcement(message).post()
    }
}
