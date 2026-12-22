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

    /// Shown when the rows the preview shows don't add up to what `git apply` writes (S2-H1).
    static let countMismatchReason = "This patch can't be shown line by line: git counts different added or removed lines "
        + "than the preview shows. Review the changes in the worktree and apply them yourself."
    static let binaryReason = "This patch changes a binary file, which the preview can't show. Apply it yourself after checking the file."

    /// Why the preview of `patch` (rows read by hunk counts, as `DiffParser` shows them) doesn't match `git apply
    /// --numstat`, or nil when every added and removed line git writes is shown. nil `numstat` = not counted (no check).
    static func countMismatch(patch: String, numstat: [PatchFileCount]?) -> String? {
        guard let numstat else { return nil }
        if numstat.contains(where: { $0.added == nil || $0.removed == nil }) { return binaryReason }
        let index = UnifiedDiffIndex(patch)
        let shownAdded = index.files.reduce(0) { $0 + $1.additions }
        let shownRemoved = index.files.reduce(0) { $0 + $1.deletions }
        let gitAdded = numstat.reduce(0) { $0 + ($1.added ?? 0) }
        let gitRemoved = numstat.reduce(0) { $0 + ($1.removed ?? 0) }
        let withRows = index.files.filter { !$0.hunks.isEmpty }.count
        let gitWithRows = numstat.filter { ($0.added ?? 0) + ($0.removed ?? 0) > 0 }.count
        guard shownAdded == gitAdded, shownRemoved == gitRemoved, withRows == gitWithRows else { return countMismatchReason }
        return nil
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
