import AppKit
import AVFoundation
import SwiftUI

/// The bundled files of a guide clip (Resources/Guides, written by `scripts/encode-guides.sh`). Nothing is downloaded.
enum GuideMedia {
    static func video(_ clip: String, dark: Bool) -> URL? {
        Bundle.module.url(forResource: name(clip, dark: dark), withExtension: "mp4")
    }

    /// The clip's most telling frame: shown with Reduce Motion, and in snapshots (video layers don't render offscreen).
    static func still(_ clip: String, dark: Bool) -> NSImage? {
        Bundle.module.url(forResource: name(clip, dark: dark), withExtension: "jpg").flatMap(NSImage.init(contentsOf:))
    }

    private static func name(_ clip: String, dark: Bool) -> String { "guide-\(clip)-\(dark ? "dark" : "light")" }
}

/// A clip playing in a loop, or its still with a Play button when Reduce Motion is on.
struct GuideVideo: View {
    var clip: String
    /// What the video shows, for VoiceOver.
    var label: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.guideReduceMotion) private var reduceMotionOverride
    @Environment(\.guideVideosPlay) private var videosPlay
    @State private var playsAnyway = false

    var body: some View {
        let dark = colorScheme == .dark
        let reduceMotion = reduceMotionOverride ?? systemReduceMotion
        ZStack {
            // The colour the clips are drawn on, so nothing flashes before the first frame.
            Color(hex: dark ? 0x0A1020 : 0xF4F5FB)
            if videosPlay, !reduceMotion || playsAnyway, let url = GuideMedia.video(clip, dark: dark) {
                LoopingVideo(url: url).id(url)
            } else {
                if let still = GuideMedia.still(clip, dark: dark) {
                    Image(nsImage: still).resizable().scaledToFit()
                }
                if videosPlay {
                    Button { playsAnyway = true } label: { Label("Play", systemImage: "play.fill") }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                        .accessibilityLabel("Play the video")
                        .padding(14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Video with sample data: \(label)")
    }
}

extension EnvironmentValues {
    /// Off in offscreen snapshots, which show the stills.
    @Entry var guideVideosPlay = true
    /// Replaces the Mac's Reduce Motion setting in tests, which SwiftUI doesn't let them set. Nil in the app.
    @Entry var guideReduceMotion: Bool?
}

/// A muted video that starts over without a gap and rests while its window can't be seen.
struct LoopingVideo: NSViewRepresentable {
    var url: URL

    func makeNSView(context: Context) -> LoopingVideoView { LoopingVideoView(url: url) }
    func updateNSView(_ view: LoopingVideoView, context: Context) {}
    static func dismantleNSView(_ view: LoopingVideoView, coordinator: ()) { view.stop() }
}

final class LoopingVideoView: NSView {
    let player = AVQueuePlayer()
    private let looper: AVPlayerLooper
    private let playerLayer: AVPlayerLayer

    init(url: URL) {
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        playerLayer = AVPlayerLayer(player: player)
        super.init(frame: .zero)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        playerLayer.videoGravity = .resizeAspect
        wantsLayer = true
        layer?.addSublayer(playerLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let window else { return player.pause() }
        NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged), name: NSWindow.didChangeOcclusionStateNotification, object: window)
        // A sheet's window reports itself visible only after it is on screen: start right away.
        player.play()
    }

    @objc private func visibilityChanged() {
        if window?.occlusionState.contains(.visible) == true { player.play() } else { player.pause() }
    }

    func stop() {
        NotificationCenter.default.removeObserver(self)
        player.pause()
        looper.disableLooping()
        player.removeAllItems()
    }
}
