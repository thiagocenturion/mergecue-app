import AgentHandoff
import AppKit
import Foundation
import MergeCueCore
import MergeCueLicensing
import Observation
import SwiftUI

extension AppModel {
    // MARK: Commands

    /// Sends a command to the backend, applies its result (banner, pasteboard, URL, preview sheet) and reloads the
    /// state. Errors become banners; returns nil on failure.
    @discardableResult
    public func send(_ command: AppCommand) async -> AppCommandResult? {
        // Pro features (D96): a calm banner instead of the command; reading and existing work never stop.
        if let feature = command.proFeature, !requirePro(feature) { return nil }
        // A preview shows what the owner typed, not what was there before (D136).
        switch command {
        case .requestActionPreview(let id, .postReply), .requestThreadActionPreview(let id, .postReply, _):
            guard await saveReplies(of: id) else { return nil }
        case .rejectResult(let id, _), .markTaskDone(let id), .cancelTask(let id), .dismissTask(let id):
            forgetReplies(of: id)
        default: break
        }
        if case .refresh = command { isRefreshing = true }
        defer { if case .refresh = command { isRefreshing = false } }
        do {
            let result = try await backend.perform(command)
            handle(result, for: command)
            if case .markTaskDone(let id) = command { await acknowledgeConversations(coveredBy: id) }
            await reload()
            return result
        } catch is CancellationError {
            // The owner stopped it (Cancel on browser sign-in): nothing to report.
            return nil
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            lastCommandError = message
            showBanner(.critical, message)
            await reload()
            return nil
        }
    }

    /// The single choke point for opening links in the browser: only https (http only to a connected instance
    /// configured with http); the account instances and well-known CI hosts open directly, any other host needs
    /// confirmation (`pendingLinkConfirmation`), everything else is refused with a banner.
    public func openLink(_ url: URL) {
        switch WebLinkPolicy.decision(for: url, instances: state.accounts.map(\.account.instance)) {
        case .open(let safe):
            environment.openURL(safe)
        case .confirm(let safe, let host):
            pendingLinkConfirmation = LinkConfirmation(url: safe, host: host)
        case .reject(let reason):
            showBanner(.attention, reason)
        }
    }

    /// Opens the link the user confirmed (re-checked: it must still be a web link).
    public func confirmPendingLink() {
        guard let pending = pendingLinkConfirmation else { return }
        pendingLinkConfirmation = nil
        guard let url = WebLinkPolicy.webURL(pending.url) else { return }
        environment.openURL(url)
    }

    /// Drops the pending link without opening it.
    public func cancelPendingLink() {
        pendingLinkConfirmation = nil
    }

    private func handle(_ result: AppCommandResult, for command: AppCommand) {
        if let command = result.handoffCommand {
            environment.copyToPasteboard(command)
        }
        if let url = result.urlToOpen {
            openLink(url)
        }
        if let preview = result.preview {
            pendingPreview = preview
        }
        if let taskID = result.createdTaskID {
            handoffOffer = HandoffOffer(taskID: taskID)
        }
        if case .approvePreview = command { pendingPreview = nil }
        if case .declinePreview = command { pendingPreview = nil }
        let tone = result.tone ?? (result.handoffCommand != nil || result.createdTaskID != nil ? .success : .neutral)
        if let message = result.message, result.showsBanner(after: command, tone: tone) {
            showBanner(tone, message)
        }
    }

    /// Refreshes all accounts.
    public func refresh() async {
        await send(.refresh(account: nil))
    }

    /// Fetches (once) the bounded CI log excerpt of a check, cache-first (D66): a stored excerpt shows at once; it is
    /// read again from the provider only when the check run changed since (re-run, new attempt or commit), and
    /// replaced when that succeeds. With nothing stored the log card shimmers while the provider is read. The read
    /// runs to completion even when the card goes away, so the next visit finds it stored.
    public func loadLog(for check: CheckKey) async {
        guard logExcerpts[check.id] == nil, !loadingLogIDs.contains(check.id) else { return }
        loadingLogIDs.insert(check.id)
        defer { loadingLogIDs.remove(check.id) }
        let stored = try? await backend.perform(.cachedCheckLog(check))
        if let excerpt = stored?.logExcerpt, let stamp = stored?.cached {
            logExcerpts[check.id] = excerpt
            if stamp.isCurrent { return }
        }
        let backend = backend
        let fetched = await Task { () -> Result<AppCommandResult, any Error> in
            do { return .success(try await backend.perform(.loadCheckLog(check))) } catch { return .failure(error) }
        }.value
        switch fetched {
        case .success(let result):
            if let excerpt = result.logExcerpt { logExcerpts[check.id] = excerpt }
        case .failure(let error) where logExcerpts[check.id] == nil:
            showBanner(.critical, (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        case .failure:
            break // The stored excerpt stays; a failed background refresh is not worth a banner.
        }
    }

    /// Seeds a log excerpt by `CheckKey.id` (snapshots render without waiting for the backend).
    public func seedLogExcerpt(_ excerpt: LogExcerpt, checkID: String) {
        logExcerpts[checkID] = excerpt
    }

    /// Copies user-visible text (redacted) and confirms with a banner.
    public func copyToPasteboard(_ text: String, confirmation: String = "Copied to the clipboard") {
        environment.copyToPasteboard(SecretRedactor.redact(text))
        showBanner(.success, confirmation)
    }

    /// Shows a banner and announces it to VoiceOver. Critical banners stay until dismissed; others dismiss
    /// themselves after `Banner.autoDismissDelay(for:)`, with the timer paused while the banner is held.
    /// A banner with an action stays a little longer (8 s), so there is time to reach its button.
    public func showBanner(_ tone: Tone, _ message: String, action: BannerAction? = nil) {
        let banner = Banner(tone: tone, message: message, action: action)
        banners.append(banner)
        if banners.count > 3 { banners.removeFirst(banners.count - 3) }
        environment.announce(message, tone)
        guard environment.autoDismissBanners, var delay = Banner.autoDismissDelay(for: tone) else { return }
        if action != nil { delay = max(delay, .seconds(8)) }
        Task { [weak self] in await self?.autoDismissBanner(banner.id, after: delay) }
    }

    /// Runs a banner's button and dismisses the banner.
    public func performBannerAction(_ banner: Banner) {
        dismissBanner(banner.id)
        switch banner.action {
        case .undoArchive(let id)?: undoArchiveFromBanner(id)
        case .showLicense?: showSettings(.license)
        case nil: break
        }
    }

    public func dismissBanner(_ id: UUID) {
        banners.removeAll { $0.id == id }
        heldBanners.remove(id)
    }
}
