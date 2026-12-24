import Foundation
import MergeCueCore
import MergeCueRuntime
import Testing
@testable import MergeCueUI

/// Browser sign-in (OAuth device flow, D118): configured from Info.plist build settings, hidden when empty.
@Suite("Browser sign-in")
@MainActor
struct BrowserSignInTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let configured = AppConfiguration(oauthClientIDs: OAuthClientIDs(github: "Ov23liTestClient01", gitlab: "a1b2c3d4e5f60718293a4b5c6d7e8f90"))

    @Test func clientIDsComeFromBuildSettingsAndDefaultEmpty() throws {
        let data = try Data(contentsOf: Self.root.appending(path: "App/Info.plist"))
        let plist = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(plist["MCGitHubOAuthClientID"] as? String == "$(MC_GITHUB_OAUTH_CLIENT_ID)")
        #expect(plist["MCGitLabOAuthClientID"] as? String == "$(MC_GITLAB_OAUTH_CLIENT_ID)")
        let yml = try String(contentsOf: Self.root.appending(path: "project.yml"), encoding: .utf8)
        #expect(yml.contains(#"MC_GITHUB_OAUTH_CLIENT_ID: """#))
        #expect(yml.contains(#"MC_GITLAB_OAUTH_CLIENT_ID: """#))
    }

    @Test func infoDictionaryValues() {
        let unexpanded = AppConfiguration.fromInfoDictionary([
            "MCGitHubOAuthClientID": "$(MC_GITHUB_OAUTH_CLIENT_ID)", "MCGitLabOAuthClientID": "",
        ])
        #expect(unexpanded.oauthClientIDs.isEmpty)
        let set = AppConfiguration.fromInfoDictionary([
            "MCGitHubOAuthClientID": "Ov23liTestClient01", "MCGitLabOAuthClientID": "a1b2c3d4e5f60718293a4b5c6d7e8f90",
        ])
        #expect(set.oauthClientIDs.github == "Ov23liTestClient01")
        #expect(set.oauthClientIDs.gitlab == "a1b2c3d4e5f60718293a4b5c6d7e8f90")
        #expect(set.offersBrowserSignIn(for: .githubCom))
        #expect(set.offersBrowserSignIn(for: .gitlabCom))
    }

    @Test func hiddenWhenUnconfiguredInDemoModeAndForBitbucket() {
        for kind in ProviderKind.allCases {
            #expect(!ConnectGuide.offersBrowserSignIn(kind: kind, configuration: .unconfigured, mode: .live))
            #expect(!ConnectGuide.offersBrowserSignIn(kind: kind, configuration: Self.configured, mode: .demo))
        }
        #expect(ConnectGuide.offersBrowserSignIn(kind: .github, configuration: Self.configured, mode: .live))
        #expect(ConnectGuide.offersBrowserSignIn(kind: .gitlab, configuration: Self.configured, mode: .live))
        #expect(ConnectGuide.offersBrowserSignIn(kind: .github, configuration: Self.configured, mode: .preview))
        #expect(!ConnectGuide.offersBrowserSignIn(kind: .bitbucketCloud, configuration: Self.configured, mode: .live))
        let githubOnly = AppConfiguration(oauthClientIDs: OAuthClientIDs(github: "Ov23liTestClient01"))
        #expect(!ConnectGuide.offersBrowserSignIn(kind: .gitlab, configuration: githubOnly, mode: .live))
    }

    @Test func previewSimulatesTheWholeFlow() async throws {
        let model = MergeCuePreview.makeModel(variant: .noAccounts)
        let begin = try #require(await model.send(.beginDeviceSignIn(DeviceSignInRequest(kind: .github))))
        let prompt = try #require(begin.deviceSignIn)
        #expect(prompt.isSimulated)
        #expect(prompt.userCode == "WDJB-MJHT")
        #expect(prompt.verificationURL.host() == "github.com")
        let finish = try #require(await model.send(.finishDeviceSignIn(id: prompt.id, label: nil)))
        #expect(finish.message?.contains("simulated") == true)
        #expect(model.state.accounts.contains { $0.account.authMethod == .oauthDeviceFlow && $0.kind == .github })
    }

    @Test func cancellingTheWaitShowsNoBanner() async throws {
        let model = MergeCuePreview.makeModel(variant: .noAccounts)
        let task = Task { await model.send(.finishDeviceSignIn(id: "preview-github", label: nil)) }
        task.cancel()
        let result = await task.value
        #expect(result == nil)
        #expect(model.lastCommandError == nil)
        #expect(!model.state.accounts.contains { $0.account.authMethod == .oauthDeviceFlow })
    }

    @Test func copyNamesTheProvider() {
        #expect(DeviceSignInCopy.signInTitle(.github) == "Sign in with GitHub")
        #expect(DeviceSignInCopy.signInTitle(.gitlab) == "Sign in with GitLab")
        #expect(DeviceSignInCopy.openTitle(.github) == "Open GitHub")
    }

    @Test func countdownCopy() {
        #expect(DeviceSignInCopy.expiry(872) == "Code expires in 14:32")
        #expect(DeviceSignInCopy.expiry(59.2) == "Code expires in 1:00")
        #expect(DeviceSignInCopy.expiry(0) == "The code expired")
    }

    @Test func promptAndRequestCarryNoSecrets() {
        let prompt = DeviceSignInPrompt.sample(kind: .gitlab, now: Date(timeIntervalSince1970: 0))
        let text = "\(prompt) \(String(reflecting: prompt))"
        #expect(!text.contains("device_code"))
        #expect(prompt.scopes == ["read_api"])
    }
}
