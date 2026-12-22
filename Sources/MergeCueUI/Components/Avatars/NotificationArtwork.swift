import AppKit
import MergeCueCore
import SwiftUI

/// The pictures of notifications (D133): the avatar of the person behind it (their initial when there is none), or a
/// status sign when nobody is: green check, yellow warning, red cross.
enum NotificationArtwork {
    /// How long a notification waits for an avatar that isn't cached yet.
    nonisolated static let patience: Duration = .seconds(4)
    private static let side: CGFloat = 128

    /// Avatars from the app's store (memory, disk, then the provider's image address).
    @Sendable nonisolated static func live(_ person: Person?, _ symbol: NotificationSymbol?) async -> Data? {
        await png(person: person, symbol: symbol, store: .shared)
    }

    /// Initials and status signs only.
    @Sendable nonisolated static func offline(_ person: Person?, _ symbol: NotificationSymbol?) async -> Data? {
        await png(person: person, symbol: symbol, store: nil)
    }

    static func png(person: Person?, symbol: NotificationSymbol?, store: AvatarImageStore?, patience: Duration = patience) async -> Data? {
        if let person {
            var image: NSImage?
            if let store, let url = person.avatarURL { image = await avatar(url, store: store, patience: patience) }
            return render(NotificationAvatar(person: person, image: image, size: side))
        }
        return symbol.flatMap { render(NotificationStatusSign(symbol: $0, size: side)) }
    }

    /// The avatar, or nil once `patience` runs out. The download goes on, so the next notification has it.
    private static func avatar(_ url: URL, store: AvatarImageStore, patience: Duration) async -> NSImage? {
        if let cached = store.cachedImage(for: url) { return cached }
        let (answers, answer) = AsyncStream.makeStream(of: Void.self)
        let download = Task { _ = await store.image(for: url); answer.yield() }
        let deadline = Task { try? await Task.sleep(for: patience); answer.yield() }
        defer { deadline.cancel(); answer.finish() }
        _ = download
        for await _ in answers { break }
        return store.cachedImage(for: url)
    }

    private static func render(_ view: some View) -> Data? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}

private struct NotificationAvatar: View {
    var person: Person
    var image: NSImage?
    var size: CGFloat

    var body: some View {
        if let image {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                .frame(width: size, height: size).clipShape(Circle())
        } else {
            InitialsAvatar(name: person.displayLabel, size: size)
        }
    }
}

/// A filled disc with a white glyph; the colours of the app's status chips, bright enough for both appearances.
private struct NotificationStatusSign: View {
    var symbol: NotificationSymbol
    var size: CGFloat

    var body: some View {
        Image(systemName: glyph)
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(color))
    }

    private var glyph: String {
        switch symbol {
        case .success: "checkmark"
        case .warning: "exclamationmark"
        case .failure: "xmark"
        }
    }

    private var color: Color {
        switch symbol {
        case .success: Color(hex: 0x12A150)
        case .warning: Color(hex: 0xE0A100)
        case .failure: Color(hex: 0xE5374B)
        }
    }
}
