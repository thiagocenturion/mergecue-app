import AgentHandoff
import Foundation

/// "Open in <agent>" in Terminal or in the agent's desktop app (D71).
extension AppModel {
    /// The agent's desktop app, when one on this Mac handles its link scheme.
    public func desktopApp(for kind: AgentKind) -> DesktopAgentApp? {
        environment.desktopAppURL(DesktopAgentLink.scheme(for: kind)).map { DesktopAgentApp(kind: kind, appURL: $0) }
    }

    /// Where Open starts `kind`: the owner's choice, or Terminal when the desktop app isn't on this Mac (anymore).
    public func openTarget(for kind: AgentKind) -> AgentOpenTarget {
        let chosen = agentOpenTargets[kind] ?? .terminal
        return chosen == .desktopApp && desktopApp(for: kind) == nil ? .terminal : chosen
    }

    /// Remembers where Open starts `kind` (Terminal is the default and isn't stored).
    public func setOpenTarget(_ target: AgentOpenTarget, for kind: AgentKind) {
        agentOpenTargets[kind] = target == .terminal ? nil : target
    }

    /// Opens `kind`'s desktop app on `directory` with `prompt` filled in. Too long a prompt opens nothing and says to
    /// copy it instead. Returns whether the app was asked to open.
    @discardableResult
    public func openInDesktopApp(_ kind: AgentKind, prompt: String, directory: String) -> Bool {
        guard let app = desktopApp(for: kind) else {
            showBanner(.attention, "\(kind.shortName)'s desktop app wasn't found on this Mac. Use Copy instead.")
            return false
        }
        let url: URL
        do {
            url = try DesktopAgentLink.url(for: kind, prompt: prompt, folder: directory)
        } catch .promptTooLong(_, let limit) {
            showBanner(.attention, "This prompt is too long for a \(app.name) link (about \(limit.formatted()) characters). "
                + "Copy it and paste it into \(app.name) instead.")
            return false
        } catch {
            showBanner(.critical, "MergeCue couldn't build the \(app.name) link. Copy the prompt instead.")
            return false
        }
        environment.openURL(url)
        let confirm = kind == .claudeCode ? " Confirm the folder there, then press Return to start." : " Press Return there to start."
        showBanner(.success, "Opened \(app.name) with the prompt for \(UIFormat.abbreviatedPath(directory))." + confirm)
        return true
    }

    func saveAgentOpenTargets() {
        let raw = Dictionary(uniqueKeysWithValues: agentOpenTargets.map { ($0.key.rawValue, $0.value.rawValue) })
        let encoded = (try? JSONEncoder().encode(raw)).flatMap { String(data: $0, encoding: .utf8) }
        environment.preferences.save(UIPreferenceKeys.agentOpenTargets, raw.isEmpty ? nil : encoded)
    }

    static func loadAgentOpenTargets(_ preferences: PreferenceStore) -> [AgentKind: AgentOpenTarget] {
        guard let data = preferences.load(UIPreferenceKeys.agentOpenTargets)?.data(using: .utf8),
              let raw = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in
            AgentKind(rawValue: key).flatMap { kind in AgentOpenTarget(rawValue: value).map { (kind, $0) } }
        })
    }
}
