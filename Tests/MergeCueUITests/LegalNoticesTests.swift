import Foundation
import Testing
@testable import MergeCueUI

/// docs/legal/app-notices.md: configuration, bundled third-party notices, legal links and copy.
@Suite("Legal notices in the app")
@MainActor
struct LegalNoticesTests {
    @Test func websiteURLIsHTTPSOnlyAndOptional() {
        #expect(AppConfiguration.fromInfoDictionary(nil) == .unconfigured)
        #expect(AppConfiguration.fromInfoDictionary(["MCWebsiteURL": ""]).websiteURL == nil)
        #expect(AppConfiguration.fromInfoDictionary(["MCWebsiteURL": "$(MC_WEBSITE_URL)"]).websiteURL == nil)
        #expect(AppConfiguration.fromInfoDictionary(["MCWebsiteURL": "http://mergecue.app"]).websiteURL == nil)
        #expect(AppConfiguration.fromInfoDictionary(["MCWebsiteURL": "https://"]).websiteURL == nil)
        let configured = AppConfiguration.fromInfoDictionary(["MCWebsiteURL": "https://mergecue.app/"])
        #expect(configured.websiteURL?.absoluteString == "https://mergecue.app")
        #expect(AppConfiguration.unconfigured.legal == nil, "web links hidden when the site isn't configured")
    }

    @Test func legalPagesUseTheFixedPaths() throws {
        let legal = try #require(AppConfiguration(websiteURL: URL(string: "https://mergecue.app")).legal)
        #expect(legal.privacy.absoluteString == "https://mergecue.app/legal/privacy.html")
        #expect(legal.terms.absoluteString == "https://mergecue.app/legal/terms.html")
        #expect(legal.refund.absoluteString == "https://mergecue.app/legal/refund.html")
        #expect(legal.eula.absoluteString == "https://mergecue.app/legal/eula.html")
        #expect(legal.acknowledgements.absoluteString == "https://mergecue.app/legal/acknowledgements.html")
        #expect(legal.overview.absoluteString == "https://mergecue.app/legal/")
    }

    @Test func bundledNoticesShipWithTheApp() throws {
        let text = try #require(ThirdPartyNotices.text)
        #expect(!text.isEmpty)
        for name in ["MCP Swift SDK", "Swift System", "SwiftLog", "EventSource", "Apache License", "MIT License"] {
            #expect(text.contains(name), "missing \(name)")
        }
    }

    @Test func copyMatchesTheSpecAndHasNoEmDash() throws {
        let legal = try #require(AppConfiguration.preview.legal)
        let consent = LegalCopy.checkoutConsent(legal)
        #expect(consent.contains("Sold by Paddle.com, our reseller and merchant of record."))
        #expect(consent.contains("(https://mergecue.app/legal/terms.html)"))
        #expect(consent.contains("(https://mergecue.app/legal/eula.html)"))
        #expect(consent.contains("(https://mergecue.app/legal/refund.html)"))
        #expect(LegalCopy.welcomeAgreement(legal).contains("(https://mergecue.app/legal/privacy.html)"))
        #expect(LegalCopy.licenseCode.hasSuffix("It is the only thing MergeCue sends to check your license."))
        for text in [consent, LegalCopy.welcomeAgreement(legal), LegalCopy.licenseCode, AboutCopy.trademarks, AboutCopy.acknowledgementsHeader] {
            #expect(!text.contains("\u{2014}"))
        }
        // The Markdown parses into real links.
        let attributed = try AttributedString(markdown: consent)
        #expect(attributed.runs.compactMap(\.link).count == 3)
    }

    @Test func ownLinksOpenOnlyHTTPSAndMail() async {
        let recorder = EnvironmentRecorder()
        let model = await makeModel(recorder: recorder)
        model.openAppLink(URL(string: "https://mergecue.app/legal/privacy.html")!)
        model.openAppLink(URL(string: "mailto:support@mergecue.app")!)
        model.openAppLink(URL(string: "http://mergecue.app")!)
        model.openAppLink(URL(string: "file:///etc/hosts")!)
        #expect(recorder.opened.map(\.absoluteString) == ["https://mergecue.app/legal/privacy.html", "mailto:support@mergecue.app"])
        model.showAcknowledgements()
        #expect(model.showsAcknowledgements)
    }

    @Test func versionText() {
        #expect(AppConfiguration.unconfigured.versionText == "Development build")
        #expect(AppConfiguration(version: "1.0.0", build: "100").versionText == "Version 1.0.0 (100)")
    }
}
