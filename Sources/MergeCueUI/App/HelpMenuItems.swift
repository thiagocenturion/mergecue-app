import AppKit
import Foundation

/// What the Help menu and the update items contain for a build's configuration (B11, app-notices.md §6). Pure, so
/// tests read it; `MainMenuBuilder` turns it into `NSMenuItem`s.
enum AppMenuContent {
    enum HelpAction: Hashable {
        case open(URL)
        case acknowledgements
        case screenGuide
    }

    /// nil entries are separators.
    static func helpItems(_ configuration: AppConfiguration) -> [(title: String, action: HelpAction)?] {
        var items: [(title: String, action: HelpAction)?] = [("How to Use This Screen", .screenGuide)]
        if let help = configuration.helpURL { items.append(("MergeCue Help", .open(help))) }
        if let mail = configuration.supportMailURL { items.append(("Contact Support…", .open(mail))) }
        items.append(nil)
        if let legal = configuration.legal {
            items.append(("Privacy Policy", .open(legal.privacy)))
            items.append(("Terms and License Agreement", .open(legal.eula)))
        }
        items.append(("Acknowledgements", .acknowledgements))
        return items
    }

    /// "Check for Updates…" appears only when the build has a feed URL.
    static func showsCheckForUpdates(_ configuration: AppConfiguration) -> Bool {
        configuration.updateFeedURL != nil
    }

    static func helpMenu(model: AppModel) -> NSMenu {
        let menu = NSMenu(title: "Help")
        for entry in helpItems(model.configuration) {
            guard let entry else {
                menu.addItem(.separator())
                continue
            }
            menu.addItem(MenuItemFactory.item(title: entry.title) {
                switch entry.action {
                case .open(let url): model.openAppLink(url)
                case .screenGuide: model.showScreenGuide()
                case .acknowledgements:
                    model.showSettings(.about)
                    model.showAcknowledgements()
                }
            })
        }
        return menu
    }
}
