import Foundation
import MergeCueCore

/// "Review with AI" (D60, D72): the side panel next to a pull/merge request's detail, and what to look for. It
/// follows the selected change request while open.
public nonisolated struct ReviewHandoffRequest: Sendable, Hashable {
    public var changeRequestID: String
    public var focus: ReviewFocus
    /// Set for "Address with AI" / "Write tests with AI" on one thread of your own change request (D76): the panel
    /// hands that thread to the agent instead of a review.
    public var thread: ThreadAIRequest?

    public init(changeRequestID: String, focus: ReviewFocus, thread: ThreadAIRequest? = nil) {
        self.changeRequestID = changeRequestID
        self.focus = focus
        self.thread = thread
    }
}

/// What the agent does with one review thread of your own change request (D76).
public nonisolated enum ThreadAIGoal: String, Sendable, Hashable, CaseIterable {
    /// Make the change the thread asks for.
    case address
    /// Write tests for the behaviour the thread is about.
    case tests

    public var title: String {
        switch self {
        case .address: "Address with AI"
        case .tests: "Write tests with AI"
        }
    }

    public var symbol: String {
        switch self {
        case .address: "sparkles"
        case .tests: "checkmark.shield"
        }
    }
}

/// One thread handed to the agent, and what for.
public nonisolated struct ThreadAIRequest: Sendable, Hashable {
    public var thread: ThreadKey
    public var goal: ThreadAIGoal

    public init(thread: ThreadKey, goal: ThreadAIGoal) {
        self.thread = thread
        self.goal = goal
    }
}

extension AppModel {
    /// Opens "Review with AI" for `key` as a side panel next to its detail (D72): on Reviews for someone else's
    /// change request, on Pull requests for your own. The click starts the change request's review task (D101), so
    /// the agent's findings come back as draft comments; the panel following another selection starts none.
    public func startReview(_ key: ChangeRequestKey, focus: ReviewFocus = .full) {
        guard aiEnabled else { return showChangeRequest(key) }
        jump(to: isOwnChangeRequest(key) ? .changeRequests : .reviews)
        selectedChangeRequestID = key.id
        reviewHandoff = ReviewHandoffRequest(changeRequestID: key.id, focus: focus)
        openMainWindow()
        if reviewTask(for: key) == nil, snapshot(key)?.summary.state == .open {
            Task { await send(.startReviewTask(key)) }
        }
    }

    /// Closes the "Review with AI" panel; the list and detail stay as they were.
    public func closeReviewPanel() {
        reviewHandoff = nil
    }

    /// "Review with AI" fits any open pull/merge request: someone else's for a review, your own as a self-review
    /// before asking others (D72). On your own it is a secondary action, never the primary one (D78); their threads
    /// also offer "Address with AI" and "Write tests with AI" (D76).
    public func showsReviewWithAI(_ key: ChangeRequestKey) -> Bool {
        aiEnabled && snapshot(key)?.summary.state == .open
    }

    /// Whether AI features show at all (Settings › Agents › Agent integration is not "No AI").
    public var aiEnabled: Bool { state.agentIntegration.allowsAI }

    /// Sidebar screens: no Tasks screen with AI off.
    public var visibleScreens: [MainScreen] {
        aiEnabled ? MainScreen.allCases : MainScreen.allCases.filter { $0 != .tasks }
    }

    /// Whether MergeCue's MCP server serves agents (integration "MCP and prompts"). Under "Prompts only" the
    /// handoff panel offers only the Without MCP prompt and nothing mentions MCP setup.
    public var mcpEnabled: Bool { state.agentIntegration.allowsMCP }

    /// Review with AI on your own change request is a self-review (D72, D78).
    public func isSelfReview(_ key: ChangeRequestKey) -> Bool {
        isOwnChangeRequest(key)
    }

    /// Thread actions fit the threads of your own open change requests (D76).
    public func showsThreadAI(_ key: ChangeRequestKey) -> Bool {
        aiEnabled && snapshot(key)?.summary.state == .open && isOwnChangeRequest(key)
    }

    /// Opens the AI side panel for one thread of your own change request (D76).
    public func startThreadAI(_ key: ChangeRequestKey, thread: ThreadKey, goal: ThreadAIGoal) {
        guard showsThreadAI(key) else { return }
        jump(to: .changeRequests)
        selectedChangeRequestID = key.id
        reviewHandoff = ReviewHandoffRequest(changeRequestID: key.id, focus: .full, thread: ThreadAIRequest(thread: thread, goal: goal))
        openMainWindow()
    }

    /// The prompt "Address with AI" / "Write tests with AI" copies or opens in `mode`, ending with the owner's
    /// custom instructions (D70, D76).
    func threadPrompt(_ snapshot: ChangeRequestSnapshot, thread: ReviewThread, goal: ThreadAIGoal, mode: AgentPromptMode) -> String {
        let link = Self.handedOffComment(in: thread, cutoff: nil).flatMap { $0.webURL ?? thread.webURL } ?? thread.webURL
        let values = promptValues(snapshot, commentURLs: link.map { [$0.absoluteString] } ?? [])
        let prompt = composed(Self.scenario(for: goal), values: values, repositoryPath: localCheckout(for: snapshot.key)) { instruction in
            switch mode {
            case .mcp: AgentPrompts.threadWithMCP(snapshot, thread: thread, goal: goal, instruction: instruction)
            case .standalone: AgentPrompts.thread(snapshot, thread: thread, goal: goal, includesDetails: agentPromptIncludesDetails,
                                                  instruction: instruction)
            }
        }
        return AgentPrompts.appendingCustomInstructions(agentCustomInstructions, to: prompt)
    }

    /// Your own PRs/MRs live on Pull requests, others' on Reviews (D54). Unknown ones count as yours.
    func isOwnChangeRequest(_ key: ChangeRequestKey) -> Bool {
        snapshot(key).map { $0.summary.involvement.contains(.authored) || $0.summary.author.remoteID == key.account.remoteUserID } ?? true
    }

    /// Where "Open in <agent>" starts the agent (D61): the repository's own folder on this Mac, as mapped during
    /// setup. A task's mapped checkout first; then a confirmed or exact mapping, then a probable one; never a
    /// mapping whose remotes point elsewhere. nil when the repository isn't mapped (copy instead).
    public func localCheckout(for key: ChangeRequestKey, task: TaskRecord? = nil) -> String? {
        if let path = task?.task.checkout?.mappedCheckoutPath { return path }
        let mappings = state.mappings.filter { $0.repo == key.repo && $0.confidence != .mismatch }
        return (mappings.first { $0.confirmedAt != nil || $0.confidence == .exact } ?? mappings.first)?.checkoutPath
    }

    /// The prompt a task's handoff copies or opens in `mode` (Without MCP: with or without the pull request's
    /// details, per `agentPromptIncludesDetails`, D69), ending with the owner's custom instructions (D70).
    func taskPrompt(_ record: TaskRecord, mode: AgentPromptMode) -> String {
        let snapshot = snapshot(record.task.origin.changeRequest)
        // A review task's prompt is the review's (D101).
        if record.task.type == .review, let snapshot { return reviewPrompt(snapshot, focus: .full, mode: mode) }
        let values = promptValues(snapshot, fallbackTitle: record.task.origin.title, url: record.task.origin.webURL,
                                  commentURLs: commentURLs(of: record.task, snapshot: snapshot))
        let prompt = composed(.address, values: values,
                              repositoryPath: localCheckout(for: record.task.origin.changeRequest, task: record)) { instruction in
            switch mode {
            // MergeCue's MCP command is the context: the agent's protocol (task, handoff code, checkout) stays.
            case .mcp: HandoffText.command(for: record.id, handoffCode: record.task.handoffCode)
                + (instruction.map { $0.isEmpty ? "" : "\n\n" + $0 } ?? "")
            case .standalone: AgentPrompts.investigate(record, snapshot: snapshot, includesDetails: agentPromptIncludesDetails,
                                                       instruction: instruction)
            }
        }
        // Sent back with notes (D108): the owner's notes travel with the task, in either mode.
        let withFeedback = AgentPrompts.appendingOwnerFeedback(record.task.ownerFeedback, mode: mode, to: prompt)
        return AgentPrompts.appendingCustomInstructions(agentCustomInstructions, to: withFeedback)
    }

    // MARK: Prompt library (D77)

    /// The handoff prompt for `scenario`: MergeCue's own (`build(nil)`), or the owner's selected prompt filled with
    /// MergeCue's context (`build("")`, the prompt without its instruction) and the change request's values.
    func composed(_ scenario: PromptScenario, values: PromptTemplate.Values?, repositoryPath: String? = nil,
                  build: (String?) -> String) -> String {
        guard let custom = promptLibrary.selected(for: scenario) else { return build(nil) }
        let context = build("").trimmingCharacters(in: .whitespacesAndNewlines)
        // Skills (D106) read as the chosen agent's own instruction: `/name` for Claude Code, `$name` for Codex.
        return PromptTemplate.fill(custom.body, context: context, values: values ?? .empty,
                                   skill: { [self] in skillInstruction($0, repositoryPath: repositoryPath) })
    }

    func promptValues(_ snapshot: ChangeRequestSnapshot?, fallbackTitle: String = "", url: URL? = nil,
                      commentURLs: [String] = []) -> PromptTemplate.Values? {
        guard let snapshot else {
            return url.map { PromptTemplate.Values(title: fallbackTitle, url: $0.absoluteString, branch: "", number: "", commentURLs: commentURLs) }
        }
        let summary = snapshot.summary
        return PromptTemplate.Values(title: summary.title, url: summary.webURL.absoluteString, branch: summary.sourceBranch,
                                     number: summary.providerKind.formattedNumber(summary.key.number), commentURLs: commentURLs)
    }

    /// Links to the comments a task hands off (D88), its main thread first, then each attached thread: in each,
    /// the comment it was created or attached for. CI items have none; a thread no longer in the snapshot is skipped.
    func commentURLs(of task: MCTask, snapshot: ChangeRequestSnapshot?) -> [String] {
        guard let snapshot else { return [] }
        let items = [(task.origin.thread, task.trigger.capturedAt)] + task.attachments.map { ($0.thread, $0.attachedAt) }
        var links: [String] = []
        for (key, cutoff) in items {
            guard let key, let thread = snapshot.thread(key),
                  let url = Self.handedOffComment(in: thread, cutoff: cutoff)?.webURL ?? thread.webURL else { continue }
            if !links.contains(url.absoluteString) { links.append(url.absoluteString) }
        }
        return links
    }

    /// The comment a thread is handed off for (D88): a task is about the newest feedback in its thread, so the
    /// latest comment from someone other than the owner, written by `cutoff` (when the task was created or the
    /// thread attached; nil: now). Falls back to the latest comment, then to any.
    static func handedOffComment(in thread: ReviewThread, cutoff: Date?) -> ReviewComment? {
        let owner = thread.key.changeRequest.account.remoteUserID
        let comments = thread.comments.filter { $0.kind != .system }.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        let written = cutoff.map { cutoff in comments.filter { $0.createdAt <= cutoff } } ?? comments
        let pool = written.isEmpty ? comments : written
        return pool.last { $0.author.remoteID != owner } ?? pool.last
    }

    /// The scenario a handoff's prompt comes from.
    static func scenario(for goal: ThreadAIGoal) -> PromptScenario { goal == .tests ? .tests : .address }

    /// Picks the prompt a scenario uses from now on (nil: MergeCue's own); the latest choice is preselected next time.
    public func usePrompt(_ id: String?, for scenario: PromptScenario) {
        promptLibrary.use(id, for: scenario)
    }

    /// Saves a new or edited prompt and selects it for its scenario.
    @discardableResult
    public func savePrompt(_ prompt: SavedPrompt) -> SavedPrompt {
        promptLibrary.save(prompt)
    }

    public func deletePrompt(_ id: String) {
        promptLibrary.delete(id)
    }

    /// "Always use this prompt" for a scenario (nil id: MergeCue's own), or back to the latest choice.
    public func pinPrompt(_ id: String?, for scenario: PromptScenario, _ pin: Bool) {
        promptLibrary.pin(id, for: scenario, pin)
    }

    /// The MCP command for a task's Copy / Open outside the handoff panel (popover, ⌘↩): the generated command
    /// with the owner's selected prompt (D77) and custom instructions, or nil (the backend's own command) when
    /// there are neither (D70).
    func mcpCommandOverride(for id: TaskID) -> String? {
        guard AgentPrompts.customInstructionsSection(agentCustomInstructions) != nil || promptLibrary.selected(for: .address) != nil,
              let record = state.tasks.first(where: { $0.id == id }) else { return nil }
        return taskPrompt(record, mode: .mcp)
    }

    /// The prompt "Review with AI" copies or opens in `mode` (Without MCP: with or without the pull request's
    /// details, per `agentPromptIncludesDetails`, D69), ending with the owner's custom instructions (D70).
    func reviewPrompt(_ snapshot: ChangeRequestSnapshot, focus: ReviewFocus, mode: AgentPromptMode) -> String {
        let prompt = composed(.review, values: promptValues(snapshot), repositoryPath: localCheckout(for: snapshot.key)) { instruction in
            switch (mode, reviewTask(for: snapshot.key)) {
            // The review task's command: the agent claims it and hands its findings back (D101).
            case (.mcp, let record?): AgentPrompts.reviewTaskWithMCP(record, snapshot: snapshot, focus: focus, instruction: instruction)
            case (.mcp, nil): AgentPrompts.reviewWithMCP(snapshot, focus: focus, instruction: instruction)
            case (.standalone, _): AgentPrompts.review(snapshot, focus: focus, includesDetails: agentPromptIncludesDetails, instruction: instruction)
            }
        }
        return AgentPrompts.appendingCustomInstructions(agentCustomInstructions, to: prompt)
    }

    /// MergeCue MCP can read a change request without a task only with whole-inbox read access.
    var mcpCanReadAnyChangeRequest: Bool { state.agentReadAccess == .allInbox }
}
