import AppKit

/// The two native buttons in the main window's title bar.
enum TitlebarButtons {
    /// "Hide / Show Sidebar" right of the traffic lights (D48) and "?" at the right end: the current screen's guide
    /// (D132). Returns the guide button, which hides on a screen without a guide.
    @discardableResult
    static func install(in window: NSWindow, target: AnyObject?, sidebar: Selector?, guide: Selector?) -> NSButton {
        let toggle = button(symbol: "sidebar.left", label: "Toggle Sidebar", toolTip: "Hide or show the sidebar (⌃⌘S)", target: target, action: sidebar)
        toggle.keyEquivalent = "s"
        toggle.keyEquivalentModifierMask = [.control, .command]
        add(toggle, at: 6, side: .leading, to: window)
        let help = button(symbol: "questionmark.circle", label: "How to use this screen", toolTip: "How to use this screen", target: target, action: guide)
        add(help, at: 2, side: .trailing, to: window)
        return help
    }

    private static func button(symbol: String, label: String, toolTip: String, target: AnyObject?, action: Selector?) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage(), target: target, action: action)
        button.bezelStyle = .accessoryBarAction
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.setButtonType(.momentaryPushIn)
        button.toolTip = toolTip
        return button
    }

    private static func add(_ button: NSButton, at x: CGFloat, side: NSLayoutConstraint.Attribute, to window: NSWindow) {
        button.frame = NSRect(x: x, y: 0, width: 30, height: 28)
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 38, height: 28))
        container.addSubview(button)
        let accessory = NSTitlebarAccessoryViewController()
        accessory.view = container
        accessory.layoutAttribute = side
        window.addTitlebarAccessoryViewController(accessory)
    }
}
