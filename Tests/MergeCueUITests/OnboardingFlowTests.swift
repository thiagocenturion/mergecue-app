import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// The 3-step setup assistant and what moved to "just in time" (B1).
@MainActor
@Suite struct OnboardingFlowTests {
    @Test("Three steps: Welcome, accounts, AI choice")
    func threeSteps() {
        #expect(OnboardingStep.allCases == [.welcome, .accounts, .agent])
        #expect(OnboardingStep.allCases.allSatisfy { !$0.title.isEmpty && !$0.symbol.isEmpty })
    }

    @Test("One primary per step: Welcome's own Connect, then Skip or Continue, then Open Inbox")
    func footer() {
        #expect(OnboardingFlow.primaryTitle(.welcome, hasAccounts: false) == nil)
        #expect(OnboardingFlow.primaryTitle(.accounts, hasAccounts: false) == "Skip for Now")
        #expect(OnboardingFlow.primaryTitle(.accounts, hasAccounts: true) == "Continue")
        #expect(OnboardingFlow.primaryTitle(.agent, hasAccounts: true) == "Open Inbox")
        #expect(!OnboardingFlow.showsBack(.welcome))
        #expect(OnboardingFlow.showsBack(.accounts) && OnboardingFlow.showsBack(.agent))
    }

    @Test("Finishing opens the Inbox with the what-next card when an account is connected")
    func finishOpensInbox() async {
        let model = await makeModel()
        model.showScreen(.settings)
        model.showOnboarding()
        model.finishOnboarding(openInbox: true)
        #expect(!model.showsOnboarding)
        #expect(model.screen == .inbox)
        #expect(model.showsFirstRunCoach)
        model.dismissFirstRunCoach()
        #expect(!model.showsFirstRunCoach)
    }

    @Test("Closing, or finishing without an account, shows no card")
    func noCardWithoutAccount() async {
        let empty = await makeModel(.noAccounts)
        empty.showOnboarding()
        empty.finishOnboarding(openInbox: true)
        #expect(!empty.showsFirstRunCoach)

        let model = await makeModel()
        model.showOnboarding()
        model.finishOnboarding()
        #expect(!model.showsFirstRunCoach)
    }

    @Test("Coach copy follows the agent integration and never mentions MCP without it")
    func coachCopy() {
        #expect(FirstRunCoachCopy.body(.mcp).contains("Fix\u{00A0}now"), "the button name never wraps")
        #expect(FirstRunCoachCopy.body(.promptsOnly).contains("any coding agent"))
        #expect(!FirstRunCoachCopy.body(.off).contains("agent"))
        for integration in AgentIntegration.allCases {
            let text = FirstRunCoachCopy.title(integration) + FirstRunCoachCopy.body(integration)
            #expect(!text.contains("\u{2014}"), "no em dash")
        }
    }

    // MARK: Notifications, just in time

    @Test("macOS is asked once, when the Inbox first has something that needs you")
    func asksWhenSomethingNeedsYou() async throws {
        let (model, backend, permission) = await liveModel(.standard)
        #expect(model.needsYouCount > 0)
        await model.askForNotificationsIfNeeded()
        try await waitUntil { await backend.permissionRequests == 1 }
        #expect(await permission.value == .authorized)
        // Later reloads and calls never ask again this launch.
        await model.reload()
        await model.askForNotificationsIfNeeded()
        #expect(await backend.permissionRequests == 1)
        #expect(!model.needsNotificationAsk)
    }

    @Test("Never asked without an account, or while the setup assistant is open")
    func doesNotAskTooEarly() async throws {
        let (empty, emptyBackend, _) = await liveModel(.noAccounts)
        await empty.askForNotificationsIfNeeded()
        #expect(await emptyBackend.permissionRequests == 0)

        let (model, backend, _) = await liveModel(.standard, onboarding: true)
        await model.askForNotificationsIfNeeded()
        #expect(await backend.permissionRequests == 0)
        model.finishOnboarding(openInbox: true)
        try await waitUntil { await backend.permissionRequests == 1 }
    }

    @Test("An answer macOS already has is never asked again")
    func alreadyDecided() async {
        let (model, backend, _) = await liveModel(.standard, initial: .denied)
        await model.askForNotificationsIfNeeded()
        #expect(await backend.permissionRequests == 0)
        #expect(!model.needsNotificationAsk)
    }

    // MARK: Helpers

    private func liveModel(_ variant: PreviewVariant, onboarding: Bool = false,
                           initial: NotificationPermission = .notDetermined) async -> (AppModel, LiveTestBackend, PermissionBox) {
        let permission = PermissionBox(initial)
        let backend = LiveTestBackend(inner: MergeCuePreview.makeBackend(variant: variant, now: testNow), permission: permission)
        var environment = AppEnvironment.fixed(now: testNow)
        environment.notificationPermission = { await permission.value }
        let model = AppModel(backend: backend, environment: environment)
        if onboarding { model.showsOnboarding = true }
        await model.reload()
        return (model, backend, permission)
    }

    private func waitUntil(_ condition: () async -> Bool) async throws {
        // Time-based with a generous deadline: a fixed number of short sleeps runs out under a loaded parallel run.
        let clock = ContinuousClock()
        let end = clock.now + .seconds(30)
        while clock.now < end {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        if await condition() { return }
        Issue.record("condition never became true")
    }
}

/// macOS's answer, as the stub reads it.
private actor PermissionBox {
    var value: NotificationPermission
    init(_ value: NotificationPermission) { self.value = value }
    func set(_ value: NotificationPermission) { self.value = value }
}

/// Preview data reported as live (the just-in-time ask only runs live), counting permission requests.
private final class LiveTestBackend: AppBackend {
    let inner: any AppBackend
    let permission: PermissionBox
    private let counter = RequestCounter()

    init(inner: any AppBackend, permission: PermissionBox) {
        self.inner = inner
        self.permission = permission
    }

    var permissionRequests: Int { get async { await counter.count } }

    var mode: BackendMode { .live }
    func loadState() async -> AppState { await inner.loadState() }
    func changes() -> AsyncStream<Void> { inner.changes() }
    func refresh() async { await inner.refresh() }
    func perform(_ command: AppCommand) async throws -> AppCommandResult {
        if case .requestNotificationPermission = command {
            await counter.increment()
            await permission.set(.authorized)
        }
        return try await inner.perform(command)
    }
}

private actor RequestCounter {
    var count = 0
    func increment() { count += 1 }
}
