import AppKit
import SwiftUI

/// How a keyboard list shows focus (B6): macOS lists show it through the selected row, never with a ring around the
/// whole list. When focus arrives from the keyboard (Tab) and nothing is selected, the first row is selected so the
/// focus is visible and ↑/↓/Return work at once; a click or the window opening selects nothing by itself.
public nonisolated enum KeyboardFocusPolicy {
    public static func selectsFirstRow(gainedFocus: Bool, hasSelection: Bool, fromKeyboard: Bool) -> Bool {
        gainedFocus && !hasSelection && fromKeyboard
    }
}

/// Makes a custom list (inbox cards, PR/MR rows, rules) keyboard-operable like a native table: the list takes
/// focus (click a row, or Tab with keyboard navigation on), ↑/↓ move the selection, Return or Space open the
/// selected row, ⌘↩ runs its primary action. The selected row draws the focus indicator (`keyboardSelectionRing`);
/// the list itself draws no ring (B6): focus from the keyboard selects the first row instead.
struct KeyboardListModifier: ViewModifier {
    var isFocused: FocusState<Bool>.Binding
    var hasSelection: Bool
    var onMove: (Int) -> Void
    var onOpen: () -> Void
    var onPrimary: (() -> Void)?
    /// Single-key triage (N2): E, S, U, F, O and `?` on the selected row; J/K move like ↓/↑. Returns whether the
    /// key did something. Never called while a text field has the keyboard.
    var onTriage: ((TriageCommand) -> Bool)?

    func body(content: Content) -> some View {
        content
            .focusable()
            .focused(isFocused)
            .focusEffectDisabled()
            .onKeyPress(.downArrow) {
                onMove(1)
                return .handled
            }
            .onKeyPress(.upArrow) {
                onMove(-1)
                return .handled
            }
            .onKeyPress(phases: .down) { press in
                guard let onTriage, let command = TriageCommand.from(press) else { return .ignored }
                switch command {
                case .next: onMove(1)
                case .previous: onMove(-1)
                default: return onTriage(command) ? .handled : .ignored
                }
                return .handled
            }
            .onKeyPress(keys: [.return, .space], phases: .down) { press in
                guard hasSelection else { return .ignored }
                if press.key == .return && press.modifiers.contains(.command) {
                    guard let onPrimary else { return .ignored }
                    onPrimary()
                } else if press.modifiers.isEmpty {
                    onOpen()
                } else {
                    return .ignored
                }
                return .handled
            }
            .onChange(of: isFocused.wrappedValue) { _, focused in
                let fromKeyboard = NSApp?.currentEvent?.type == .keyDown
                if KeyboardFocusPolicy.selectsFirstRow(gainedFocus: focused, hasSelection: hasSelection, fromKeyboard: fromKeyboard) {
                    onMove(1)
                }
            }
    }
}

extension View {
    /// Arrow-key selection, Return/Space to open and ⌘↩ for the primary action (see `KeyboardListModifier`).
    func keyboardList(isFocused: FocusState<Bool>.Binding, hasSelection: Bool, onMove: @escaping (Int) -> Void,
                      onOpen: @escaping () -> Void, onPrimary: (() -> Void)? = nil,
                      onTriage: ((TriageCommand) -> Bool)? = nil) -> some View {
        modifier(KeyboardListModifier(isFocused: isFocused, hasSelection: hasSelection, onMove: onMove, onOpen: onOpen,
                                      onPrimary: onPrimary, onTriage: onTriage))
    }

    /// The selected row of a focused keyboard list: a full-opacity 2 pt focus-ring border (≥ 3:1 on every surface).
    func keyboardSelectionRing(_ active: Bool, cornerRadius: CGFloat) -> some View {
        overlay {
            if active {
                SmoothRect(radius: cornerRadius)
                    .strokeBorder(Theme.focusRing, lineWidth: 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
