import SwiftUI
import AppKit

/// Full screen lyric stage. Draws the selected effect plus the background.
public struct LyricsStage: View {
    public let session: Session
    /// When set, the stage draws this moment and does not run its own clock.
    /// The screen saver passes the time from its own timer.
    public let fixedTime: Date?
    public var settings: AppSettings { session.settings }

    public init(session: Session, time: Date? = nil) {
        self.session = session
        self.fixedTime = time
    }

    public var body: some View {
        ZStack {
            BackgroundView(settings: settings, artworkPath: session.track.artworkPath)

            if session.lines.isEmpty {
                EmptyStage(session: session)
            } else if let fixedTime {
                canvas(at: fixedTime)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / max(settings.maxFPS, 10), paused: false)) { tick in
                    canvas(at: tick.date)
                }
            }

            if settings.showTitle && session.track.isReal {
                VStack {
                    Spacer()
                    Text("\(session.track.title)  ·  \(session.track.artist)")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.bottom, 26)
                }
                .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
    }

    private func canvas(at date: Date) -> some View {
        Canvas { context, size in
            var ctx = context
            let renderer = Renderer(settings: settings,
                                    timeline: session.timeline,
                                    size: size,
                                    t: session.position(at: date))
            renderer.draw(into: &ctx)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Background

public struct BackgroundView: View {
    let settings: AppSettings
    let artworkPath: String?
    @State private var artwork: NSImage?

    public init(settings: AppSettings, artworkPath: String?) {
        self.settings = settings
        self.artworkPath = artworkPath
    }

    public var body: some View {
        ZStack {
            switch settings.background {
            case .clear:
                Color.clear
            case .dim:
                Color.black.opacity(settings.dimOpacity)
            case .gradient:
                LinearGradient(colors: [settings.gradientTop.color, settings.gradientBottom.color],
                               startPoint: .top, endPoint: .bottom)
                    .opacity(max(settings.dimOpacity, 0.4))
            case .artwork:
                ZStack {
                    Color.black
                    if let artwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: CGFloat(settings.artworkBlur))
                            .opacity(0.9)
                    }
                    Color.black.opacity(settings.dimOpacity)
                }
                .clipped()
            }
        }
        .onAppear { loadArtwork() }
        .onChange(of: artworkPath) { _, _ in loadArtwork() }
    }

    private func loadArtwork() {
        artwork = ArtworkCache.shared.image(path: artworkPath)
    }
}

// MARK: - Empty state

struct EmptyStage: View {
    let session: Session

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: session.track.isReal ? "text.quote" : "music.note")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.white.opacity(0.35))
            Text(session.track.isReal ? session.track.title : "Nothing is playing")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
            Text(subtitle)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 720)
    }

    private var subtitle: String {
        if !session.status.isEmpty && !session.track.isReal { return session.status }
        if session.track.isReal { return session.status.isEmpty ? "No synced lyrics found for \(session.track.artist)" : session.status }
        return "Start a song in Apple Music or Spotify"
    }
}
