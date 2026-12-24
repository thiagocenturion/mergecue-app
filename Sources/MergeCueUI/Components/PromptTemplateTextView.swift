import AgentHandoff
import AppKit
import SwiftUI

/// What the prompt editor shows over its text (D88): the variable suggestions while one is typed, and the details
/// of a variable the owner clicked. Rects are in the editor's own coordinates (top-left origin).
@MainActor @Observable
final class PromptEditorController {
    struct Completion: Equatable {
        var query: PromptCompletion.Query
        var suggestions: [PromptVariable]
        var selection: Int
        /// Where the typed `{` is, to place the list under it.
        var anchor: CGRect
    }

    struct TokenDetail: Equatable {
        var token: PromptTemplate.Token
        var anchor: CGRect
    }

    /// Skills matching what follows a typed `/` (D106).
    struct SkillCompletionState: Equatable {
        var query: PromptCompletion.Query
        var suggestions: [AgentSkill]
        var selection: Int
        var anchor: CGRect
    }

    /// A clicked `{{skill:name}}`.
    struct SkillDetail: Equatable {
        var name: String
        var anchor: CGRect
    }

    var completion: Completion?
    var detail: TokenDetail?
    var skillCompletion: SkillCompletionState?
    var skillDetail: SkillDetail?
    var scenario: PromptScenario = .address
    /// The owner's skills offered after `/` (empty: `/` is plain text).
    var skills: [AgentSkill] = []
    @ObservationIgnored weak var textView: PromptTokenTextView?

    /// Writes `variable` in place of what is being typed (or at the caret, from the list under the editor).
    func insert(_ variable: PromptVariable) {
        guard let textView else { return }
        let text = textView.string
        let caret = textView.selectedRange()
        let query = completion?.query ?? PromptCompletion.Query(range: caret, text: "")
        let edit = PromptCompletion.apply(variable, to: text, replacing: query)
        completion = nil
        textView.window?.makeFirstResponder(textView)
        if textView.shouldChangeText(in: edit.range, replacementString: edit.insertion) {
            textView.replaceCharacters(in: edit.range, with: edit.insertion)
            textView.didChangeText()
        }
        textView.setSelectedRange(NSRange(location: edit.caret, length: 0))
    }

    /// Types `text` at the end, one character at a time, as the owner would (snapshots).
    func type(_ text: String) {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        for character in text {
            let end = (textView.string as NSString).length
            textView.setSelectedRange(NSRange(location: end, length: 0))
            textView.insertText(String(character), replacementRange: NSRange(location: end, length: 0))
        }
    }

    /// Writes `skill`'s chip (and its inputs, pre-filled) in place of the typed `/name`, or at the caret.
    func insertSkill(_ skill: AgentSkill) {
        guard let textView else { return }
        let caret = textView.selectedRange()
        let insertion = PromptTemplate.skillInsertion(skill, scenario: scenario)
        let edit: (range: NSRange, insertion: String, caret: Int)
        if let query = skillCompletion?.query {
            edit = SkillCompletion.apply(insertion, to: textView.string, replacing: query)
        } else {
            let text = textView.string as NSString
            // A space before the chip when it would touch a word.
            let needsSpace = caret.location > 0 && !CharacterSet.whitespacesAndNewlines
                .contains(UnicodeScalar(text.character(at: caret.location - 1)) ?? " ")
            let written = (needsSpace ? " " : "") + insertion
            edit = (caret, written, caret.location + (written as NSString).length)
        }
        skillCompletion = nil
        completion = nil
        textView.window?.makeFirstResponder(textView)
        if textView.shouldChangeText(in: edit.range, replacementString: edit.insertion) {
            textView.replaceCharacters(in: edit.range, with: edit.insertion)
            textView.didChangeText()
        }
        textView.setSelectedRange(NSRange(location: edit.caret, length: 0))
    }

    func moveSkillSelection(by step: Int) {
        guard var skillCompletion, !skillCompletion.suggestions.isEmpty else { return }
        let count = skillCompletion.suggestions.count
        skillCompletion.selection = (skillCompletion.selection + step + count) % count
        self.skillCompletion = skillCompletion
    }

    func moveSelection(by step: Int) {
        guard var completion, !completion.suggestions.isEmpty else { return }
        let count = completion.suggestions.count
        completion.selection = (completion.selection + step + count) % count
        self.completion = completion
    }
}

/// The prompt text with every `{{variable}}` on a soft rounded tint (D88). Typing `{` opens the suggestions;
/// ↑ ↓ move, Return or Tab writes the variable, Escape closes the list. Clicking a variable shows what it is.
struct PromptTemplateTextView: NSViewRepresentable {
    @Binding var text: String
    var scenario: PromptScenario
    var controller: PromptEditorController
    /// The owner's skills (D106): offered after `/`, and their chips tinted.
    var skills: [AgentSkill] = []

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> FlippedContainer {
        let storage = NSTextStorage()
        let layout = TokenLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        let textView = PromptTokenTextView(frame: .zero, textContainer: container)
        textView.coordinator = context.coordinator
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 2, height: 4)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.font = Coordinator.font
        textView.typingAttributes = Coordinator.baseAttributes
        textView.setAccessibilityLabel("Prompt text")
        textView.string = text

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = textView
        let root = FlippedContainer()
        root.addSubview(scroll)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: root.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        context.coordinator.root = root
        controller.textView = textView
        controller.scenario = scenario
        controller.skills = skills
        context.coordinator.highlight(textView)
        return root
    }

    func updateNSView(_ root: FlippedContainer, context: Context) {
        context.coordinator.parent = self
        guard let textView = controller.textView else { return }
        var changed = false
        if textView.string != text {
            textView.string = text
            changed = true
        }
        if controller.scenario != scenario {
            controller.scenario = scenario
            changed = true
        }
        if controller.skills != skills {
            controller.skills = skills
            changed = true
        }
        if changed { context.coordinator.highlight(textView) }
    }

    /// An `NSView` with a top-left origin, so rects convert straight into SwiftUI's overlay coordinates.
    final class FlippedContainer: NSView {
        override var isFlipped: Bool { true }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PromptTemplateTextView
        weak var root: FlippedContainer?

        static let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        static var baseAttributes: [NSAttributedString.Key: Any] {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = 3
            return [.font: font, .foregroundColor: Palette.textPrimary.nsColor, .paragraphStyle: paragraph]
        }

        init(_ parent: PromptTemplateTextView) {
            self.parent = parent
        }

        private var controller: PromptEditorController { parent.controller }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? PromptTokenTextView else { return }
            parent.text = textView.string
            highlight(textView)
            updateCompletion(textView)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? PromptTokenTextView else { return }
            // Moving the caret out of the variable or skill being typed closes the list.
            let caret = textView.selectedRange()
            if let completion = controller.completion {
                let end = completion.query.range.location + completion.query.range.length
                if caret.length > 0 || caret.location != end { controller.completion = nil }
            }
            if let completion = controller.skillCompletion {
                let end = completion.query.range.location + completion.query.range.length
                if caret.length > 0 || caret.location != end { controller.skillCompletion = nil }
            }
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            if let completion = controller.skillCompletion {
                switch selector {
                case #selector(NSResponder.moveUp(_:)):
                    controller.moveSkillSelection(by: -1)
                    return true
                case #selector(NSResponder.moveDown(_:)):
                    controller.moveSkillSelection(by: 1)
                    return true
                case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
                    controller.insertSkill(completion.suggestions[completion.selection])
                    return true
                case #selector(NSResponder.cancelOperation(_:)):
                    controller.skillCompletion = nil
                    return true
                default:
                    break
                }
            }
            if selector == #selector(NSResponder.cancelOperation(_:)), controller.skillDetail != nil {
                controller.skillDetail = nil
                return true
            }
            if let completion = controller.completion {
                switch selector {
                case #selector(NSResponder.moveUp(_:)):
                    controller.moveSelection(by: -1)
                    return true
                case #selector(NSResponder.moveDown(_:)):
                    controller.moveSelection(by: 1)
                    return true
                case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
                    controller.insert(completion.suggestions[completion.selection])
                    return true
                case #selector(NSResponder.cancelOperation(_:)):
                    controller.completion = nil
                    return true
                default:
                    break
                }
            }
            if selector == #selector(NSResponder.cancelOperation(_:)), controller.detail != nil {
                controller.detail = nil
                return true
            }
            // Backspace right after a variable removes all of it.
            if selector == #selector(NSResponder.deleteBackward(_:)) {
                let caret = textView.selectedRange()
                let whole = PromptTemplate.tokens(in: textView.string).filter { $0.variable != nil }.map(\.range)
                    + PromptTemplate.skillTokens(in: textView.string).map(\.range)
                if caret.length == 0, let range = whole.first(where: { NSMaxRange($0) == caret.location }),
                   textView.shouldChangeText(in: range, replacementString: "") {
                    textView.replaceCharacters(in: range, with: "")
                    textView.didChangeText()
                    return true
                }
            }
            return false
        }

        /// Opens, filters or closes the suggestions after an edit.
        func updateCompletion(_ textView: PromptTokenTextView) {
            let caret = textView.selectedRange()
            updateSkillCompletion(textView, caret: caret)
            guard caret.length == 0, let query = PromptCompletion.query(in: textView.string, caret: caret.location) else {
                controller.completion = nil
                return
            }
            let suggestions = PromptCompletion.suggestions(for: query.text, scenario: controller.scenario)
            guard !suggestions.isEmpty else {
                controller.completion = nil
                return
            }
            let previous = controller.completion
            // Keep the highlighted row while it still matches, else start from the best match.
            let kept = previous.flatMap { old in suggestions.firstIndex { $0 == old.suggestions[safe: old.selection] } }
            controller.completion = PromptEditorController.Completion(
                query: query, suggestions: suggestions, selection: kept ?? 0,
                anchor: rect(of: NSRange(location: query.range.location, length: 1), in: textView)
            )
            controller.detail = nil
        }

        /// Opens, filters or closes the skill suggestions after an edit (D106).
        private func updateSkillCompletion(_ textView: PromptTokenTextView, caret: NSRange) {
            guard caret.length == 0, !controller.skills.isEmpty,
                  let query = SkillCompletion.query(in: textView.string, caret: caret.location) else {
                controller.skillCompletion = nil
                return
            }
            let suggestions = SkillCompletion.suggestions(for: query.text, in: controller.skills)
            guard !suggestions.isEmpty else {
                controller.skillCompletion = nil
                return
            }
            let previous = controller.skillCompletion
            let kept = previous.flatMap { old in suggestions.firstIndex { $0 == old.suggestions[safe: old.selection] } }
            controller.skillCompletion = PromptEditorController.SkillCompletionState(
                query: query, suggestions: suggestions, selection: kept ?? 0,
                anchor: rect(of: NSRange(location: query.range.location, length: 1), in: textView)
            )
            controller.detail = nil
            controller.skillDetail = nil
        }

        /// A click inside a variable shows what it is; inside a skill chip, the skill's details.
        func clicked(at location: Int, in textView: PromptTokenTextView) {
            if let skill = PromptTemplate.skillTokens(in: textView.string).first(where: { $0.range.location < location && location < NSMaxRange($0.range) }) {
                controller.completion = nil
                controller.skillCompletion = nil
                controller.detail = nil
                controller.skillDetail = PromptEditorController.SkillDetail(name: skill.name, anchor: rect(of: skill.range, in: textView))
                return
            }
            controller.skillDetail = nil
            guard let token = PromptTemplate.tokens(in: textView.string).first(where: { $0.range.location < location && location < NSMaxRange($0.range) })
            else {
                controller.detail = nil
                return
            }
            controller.completion = nil
            controller.detail = PromptEditorController.TokenDetail(token: token, anchor: rect(of: token.range, in: textView))
        }

        /// Plain text everywhere, then a tint on every `{{variable}}`: accent when MergeCue fills it here, amber when
        /// it doesn't (an unknown name, or one empty in this scenario).
        func highlight(_ textView: PromptTokenTextView) {
            guard let storage = textView.textStorage else { return }
            let whole = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.setAttributes(Self.baseAttributes, range: whole)
            for token in PromptTemplate.tokens(in: storage.string) {
                let known = token.variable?.isAvailable(in: controller.scenario) ?? false
                storage.addAttributes([
                    .backgroundColor: (known ? Palette.accent : Palette.waiting).nsColor.withAlphaComponent(0.16),
                    .foregroundColor: (known ? Palette.accentText : Palette.waitingText).nsColor,
                    .promptToken: token.name,
                ], range: token.range)
            }
            // Skill chips (D106): violet when the skill was found, amber when it wasn't.
            let names = Set(controller.skills.map(\.name))
            for token in PromptTemplate.skillTokens(in: storage.string) {
                let known = names.contains(token.name)
                storage.addAttributes([
                    .backgroundColor: (known ? Palette.violet : Palette.waiting).nsColor.withAlphaComponent(0.18),
                    .foregroundColor: (known ? Palette.violetText : Palette.waitingText).nsColor,
                    .promptToken: token.name,
                ], range: token.range)
            }
            storage.endEditing()
            textView.typingAttributes = Self.baseAttributes
        }

        /// `range` in the editor's coordinates (top-left origin).
        private func rect(of range: NSRange, in textView: NSTextView) -> CGRect {
            guard let layout = textView.layoutManager, let container = textView.textContainer, let root else { return .zero }
            let length = (textView.string as NSString).length
            let clamped = NSRange(location: min(range.location, length), length: min(range.length, max(0, length - range.location)))
            let glyphs = layout.glyphRange(forCharacterRange: clamped, actualCharacterRange: nil)
            var rect = layout.boundingRect(forGlyphRange: glyphs, in: container)
            if clamped.length == 0 { rect = layout.extraLineFragmentRect.isEmpty ? rect : layout.extraLineFragmentRect }
            rect = rect.offsetBy(dx: textView.textContainerOrigin.x, dy: textView.textContainerOrigin.y)
            return root.convert(rect, from: textView)
        }
    }
}

/// The prompt's `NSTextView`: reports clicks inside a variable to the coordinator.
final class PromptTokenTextView: NSTextView {
    weak var coordinator: PromptTemplateTextView.Coordinator?

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        let selection = selectedRange()
        guard event.clickCount == 1, event.modifierFlags.intersection([.shift, .command]).isEmpty, selection.length == 0 else { return }
        coordinator?.clicked(at: selection.location, in: self)
    }
}

/// Draws a variable's tint as a rounded pill instead of a hard rectangle.
nonisolated final class TokenLayoutManager: NSLayoutManager {
    override func fillBackgroundRectArray(_ rectArray: UnsafePointer<NSRect>, count rectCount: Int, forCharacterRange charRange: NSRange,
                                          color: NSColor) {
        guard let storage = textStorage, charRange.location < storage.length,
              storage.attribute(.promptToken, at: charRange.location, effectiveRange: nil) != nil else {
            super.fillBackgroundRectArray(rectArray, count: rectCount, forCharacterRange: charRange, color: color)
            return
        }
        color.setFill()
        for index in 0..<rectCount {
            let rect = rectArray[index].insetBy(dx: -2, dy: 0.5)
            NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
        }
    }
}

extension NSAttributedString.Key {
    /// Marks the characters of a `{{variable}}` in the prompt editor (its name).
    nonisolated static let promptToken = NSAttributedString.Key("MergeCuePromptToken")
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
