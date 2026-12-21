import Foundation
import MergeCueLicensing
import Testing
@testable import MergeCueUI

/// Release configuration (payments.md P1): keys come from build settings, never literal values in App/Info.plist;
/// an expanded `https:/$()/…` value works, an unexpanded one is off.
@Suite("Release configuration")
struct ReleaseConfigTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func infoPlistReadsEveryReleaseValueFromBuildSettings() throws {
        let data = try Data(contentsOf: Self.root.appending(path: "App/Info.plist"))
        let plist = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let expected = [
            "MCLicensingRCPublicKey": "$(MC_LICENSING_RC_PUBLIC_KEY)",
            "MCLicensingCheckoutURL": "$(MC_LICENSING_CHECKOUT_URL)",
            "MCWebsiteURL": "$(MC_WEBSITE_URL)",
            "MCUpdateFeedURL": "$(MC_UPDATE_FEED_URL)",
            "MCSupportEmail": "$(MC_SUPPORT_EMAIL)",
            "CFBundleShortVersionString": "$(MARKETING_VERSION)",
            "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
        ]
        for (key, value) in expected {
            #expect(plist[key] as? String == value, "\(key)")
        }
        #expect((plist["NSHumanReadableCopyright"] as? String)?.contains("$(MC_COPYRIGHT_HOLDER)") == true)
    }

    @Test func projectIsVersionOneWithBuildHundredAndSafeDefaults() throws {
        let yml = try String(contentsOf: Self.root.appending(path: "project.yml"), encoding: .utf8)
        #expect(yml.contains("MARKETING_VERSION: 1.0.0"))
        #expect(yml.contains("CURRENT_PROJECT_VERSION: 100"))
        #expect(yml.contains(#"MC_LICENSING_RC_PUBLIC_KEY: """#), "no key is committed")
        #expect(yml.contains(#"MC_LICENSING_CHECKOUT_URL: """#), "no checkout link is committed")
    }

    @Test func unexpandedValuesAreOffAndExpandedOnesWork() {
        let unexpanded: [String: Any] = [
            "MCLicensingRCPublicKey": "$(MC_LICENSING_RC_PUBLIC_KEY)", "MCLicensingCheckoutURL": "$(MC_LICENSING_CHECKOUT_URL)",
            "MCWebsiteURL": "$(MC_WEBSITE_URL)", "MCUpdateFeedURL": "$(MC_UPDATE_FEED_URL)", "MCSupportEmail": "$(MC_SUPPORT_EMAIL)",
        ]
        #expect(LicensingConfiguration.fromInfoDictionary(unexpanded) == nil)
        let app = AppConfiguration.fromInfoDictionary(unexpanded)
        #expect(app.websiteURL == nil && app.updateFeedURL == nil && app.supportEmail == nil)

        // What xcodebuild writes for `https:/$()/…` once expanded.
        let expanded: [String: Any] = [
            "MCLicensingRCPublicKey": "rcb_public_example", "MCLicensingCheckoutURL": "https://pay.rev.cat/example-token",
            "MCWebsiteURL": "https://mergecue.app", "MCUpdateFeedURL": "https://mergecue.app/version.json",
            "CFBundleShortVersionString": "1.0.0", "CFBundleVersion": "100",
        ]
        #expect(LicensingConfiguration.fromInfoDictionary(expanded)?.checkoutURL.absoluteString == "https://pay.rev.cat/example-token")
        let configured = AppConfiguration.fromInfoDictionary(expanded)
        #expect(configured.updateFeedURL?.absoluteString == "https://mergecue.app/version.json")
        #expect(configured.versionText == "Version 1.0.0 (100)")
        #expect(configured.supportEmail == nil, "support hidden until an address is configured")
    }
}
