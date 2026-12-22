import Foundation
import Testing

/// Privacy purpose strings in App/Info.plist (bundle audit F1). The checkout search walks ~/Documents and git runs in
/// mapped checkouts anywhere (Desktop, Downloads, external and network volumes), so macOS shows a Files and Folders
/// prompt for each of them. Every prompt must explain itself, in plain copy without an em dash.
@Suite("Usage descriptions")
struct UsageDescriptionTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The Files and Folders classes the checkout scan and git can touch.
    static let filesAndFolders = [
        "NSDocumentsFolderUsageDescription",
        "NSDesktopFolderUsageDescription",
        "NSDownloadsFolderUsageDescription",
        "NSRemovableVolumesUsageDescription",
        "NSNetworkVolumesUsageDescription",
    ]

    static func infoPlist() throws -> [String: Any] {
        let data = try Data(contentsOf: root.appending(path: "App/Info.plist"))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test func everyFolderTheAppCanTouchHasAPurposeString() throws {
        let plist = try Self.infoPlist()
        for key in Self.filesAndFolders {
            let value = (plist[key] as? String) ?? ""
            #expect(value.count > 40, "\(key) is missing or too short")
            #expect(value.hasPrefix("MergeCue "), "\(key) should say who asks")
            #expect(value.contains("Nothing leaves your Mac."), "\(key) should say the data stays local")
        }
    }

    @Test func purposeStringsAreCalmPlainCopy() throws {
        let plist = try Self.infoPlist()
        let usageKeys = plist.keys.filter { $0.hasPrefix("NS") && $0.hasSuffix("UsageDescription") }.sorted()
        #expect(usageKeys.count >= Self.filesAndFolders.count + 1, "calendar plus the Files and Folders strings")
        for key in usageKeys {
            let value = try #require(plist[key] as? String, "\(key) is not a string")
            #expect(!value.contains("\u{2014}"), "\(key) has an em dash")
            #expect(!value.contains("$("), "\(key) must be literal text, not a build setting")
            #expect(!value.trimmingCharacters(in: .whitespaces).isEmpty, "\(key) is empty")
            #expect(value.hasSuffix("."), "\(key) should end as a sentence")
        }
    }
}
