import AppKit
import MergeCueCore
import Testing
@testable import MergeCueUI

@Suite("Notification pictures")
struct NotificationArtworkTests {
    private let person = Person(remoteID: "1", username: "tomas", displayName: "Tomás", avatarURL: nil, isBot: false)

    @Test func peopleGetARoundPictureWithoutTheNetwork() async throws {
        let data = try #require(await NotificationArtwork.offline(person, nil))
        let image = try #require(NSBitmapImageRep(data: data))
        #expect(image.pixelsWide == 256 && image.pixelsHigh == 256)
        #expect(image.colorAt(x: 0, y: 0)?.alphaComponent == 0, "round")
        #expect(image.colorAt(x: 128, y: 12)?.alphaComponent == 1)
    }

    @Test func statusSignsAreGreenYellowAndRed() async throws {
        func fill(_ symbol: NotificationSymbol) async throws -> NSColor {
            let data = try #require(await NotificationArtwork.offline(nil, symbol))
            let color = NSBitmapImageRep(data: data)?.colorAt(x: 128, y: 16)
            return try #require(color?.usingColorSpace(.sRGB))
        }
        let (green, yellow, red) = (try await fill(.success), try await fill(.warning), try await fill(.failure))
        #expect(green.greenComponent > green.redComponent + 0.2)
        #expect(yellow.redComponent > 0.7 && yellow.greenComponent > 0.5 && yellow.blueComponent < 0.4)
        #expect(red.redComponent > red.greenComponent + 0.4)
    }

    @Test func nobodyAndNoStatusKeepsTheAppIcon() async {
        #expect(await NotificationArtwork.offline(nil, nil) == nil)
    }
}
