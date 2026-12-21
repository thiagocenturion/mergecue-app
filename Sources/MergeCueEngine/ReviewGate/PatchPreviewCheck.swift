import Foundation
import MergeCueCore

/// H1: the apply-patch preview shows the patch with secret-looking values masked (`SecretRedactor`), while the raw
/// patch is what gets applied. Masking a value inside a line is fine (the owner still sees the line); masking that
/// removes lines, file headers or hunk headers is not, because the preview would no longer show everything that
/// will be written. These checks decide which of the two happened.
enum PatchPreviewCheck {
    /// Shown when masking changed the patch's shape, so the preview cannot be approved.
    static let hiddenStructureReason = "MergeCue masked text that looks like a secret, and that also hid part of the patch "
        + "(whole lines, or file or hunk headers), so this preview doesn't show everything that would be applied. "
        + "Review the changes in the worktree and apply them yourself."

    /// Shown when masking only replaced values inside lines.
    static let maskedValuesWarning = "Values that look like secrets are masked in this preview. The patch applies them as written."

    /// Why `shown` (the redacted patch) no longer reflects `raw`, or nil when it shows every line and header.
    static func hiddenStructure(raw: String, shown: String) -> String? {
        guard raw != shown else { return nil }
        let rawLines = lines(raw), shownLines = lines(shown)
        if rawLines.count != shownLines.count || headers(rawLines) != headers(shownLines) {
            return hiddenStructureReason
        }
        return nil
    }

    /// The warning for invisible or text-direction characters in the raw patch (M1), or nil when there are none.
    static func invisibleCharactersWarning(_ raw: String) -> String? {
        guard let found = InvisibleText.summary(raw) else { return nil }
        let noun = found.count == 1 ? "character" : "characters"
        return "The patch contains \(found.count) invisible or text-direction \(noun) (\(found.codes)). "
            + "They are shown as ⟦U+…⟧ and are applied as written."
    }

    /// `diff --git …` and `@@ … @@` lines, in order: the patch's file and hunk structure.
    static func headers(_ lines: [Substring.UTF8View]) -> [String] {
        lines.compactMap { line in
            let text = String(decoding: line, as: UTF8.self)
            return text.hasPrefix("diff --git ") || text.hasPrefix("@@ ") ? text : nil
        }
    }

    /// Lines split on the `\n` byte (a `\r\n` pair is one `Character`, so `String.split` would miss it).
    static func lines(_ text: String) -> [Substring.UTF8View] {
        text.utf8.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
    }
}
