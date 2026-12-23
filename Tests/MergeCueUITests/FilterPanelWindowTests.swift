import AppKit
import MergeCueCore
@testable import MergeCueUI
import SwiftUI
import Testing

/// The filter icon in a real window: a click opens its panel, and the panel stays open while filters are picked and
/// the icon grows to show their number (D152).
@MainActor
@Suite("Filter panel in a real window", .serialized)
struct FilterPanelWindowTests {
    @MainActor final class Host {
        let model: AppModel
        let window: NSWindow
        let hosting: NSView

        init(width: CGFloat) {
            let state = MergeCuePreview.makeState(variant: .standard, now: testNow)
            model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), initialState: state,
                             environment: .fixed(now: testNow))
            model.screen = .reviews
            hosting = NSHostingView(rootView: MainWindowView(model: model).environment(\.isLiveRendering, false)
                .transaction { $0.disablesAnimations = true })
            window = NSWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: width, height: 800),
                              styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = hosting
            window.orderFrontRegardless()
            settle()
        }

        func settle(_ seconds: TimeInterval = 0.06) {
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(seconds))
            hosting.layoutSubtreeIfNeeded()
        }

        var panel: NSWindow? { window.childWindows?.first { $0.isVisible } }

        func click(x: CGFloat, y: CGFloat) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                guard let event = NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 800 - y), modifierFlags: [],
                                                     timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                     context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
                window.sendEvent(event)
            }
        }

        /// The search field, whose middle the icon shares.
        var searchField: NSTextField? {
            var queue: [NSView] = [hosting]
            while !queue.isEmpty {
                let view = queue.removeFirst()
                if let field = view as? NSTextField, field.isEditable { return field }
                queue += view.subviews
            }
            return nil
        }
    }

    @Test("The panel opens beside the search field and stays open while filters are picked", arguments: [1180.0, 1440.0])
    func opensAndStaysOpen(width: Double) throws {
        let host = Host(width: width)
        defer { host.window.close() }
        let field = try #require(host.searchField)
        let frame = field.convert(field.bounds, to: nil)
        let y = 800 - frame.midY
        var x = frame.maxX + 12
        while host.panel == nil, x < frame.maxX + 90 {
            host.click(x: x, y: y)
            host.settle()
            x += 12
        }
        let panel = try #require(host.panel, "no panel opened right of the search field")
        #expect(panel.frame.width >= FilterPanel<EmptyView>.width)
        #expect(panel.frame.height > 300)

        for option in [ChangeRequestFilterOption.review(.requested), .review(.reapproval), .checks(.passing)] {
            host.model.toggleFilter(option, in: .reviews)
            host.settle()
            #expect(host.panel === panel, "the panel closed after \(option)")
        }
        #expect(host.model.appliedFilters(.reviews).count == 3)
        host.model.clearAppliedFilters(.reviews)
        host.settle()
        #expect(host.panel === panel)
    }
}
