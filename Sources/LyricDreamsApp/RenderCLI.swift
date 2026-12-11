import AppKit
import SwiftUI
import LyricCore

/// Headless renderer used to check the effects without watching the screen.
/// Usage: LyricDreams --render <effect> <seconds> <output.png>
@MainActor
enum RenderCLI {
    nonisolated static func lyricsTest(title: String, artist: String) -> Int32 {
        var track = Track(title: title, artist: artist, album: "", duration: 0)
        track.duration = 0
        let semaphore = DispatchSemaphore(value: 0)
        var output: [LyricLine] = []
        Task {
            output = await LyricsProvider.shared.lyrics(for: track)
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 30)
        print("lines: \(output.count)")
        for line in output.prefix(6) {
            print(String(format: "[%6.2f] %@  (words: %d)", line.start, line.text, line.words.count))
        }
        return output.isEmpty ? 1 : 0
    }

    static func run(arguments: [String]) -> Int32 {
        if arguments.count >= 4 && arguments[1] == "--lyrics" {
            return lyricsTest(title: arguments[2], artist: arguments[3])
        }

        guard arguments.count >= 5,
              arguments[1] == "--render",
              let effect = LyricEffect(rawValue: arguments[2]),
              let time = Double(arguments[3]) else {
            FileHandle.standardError.write(Data("usage: LyricDreams --render <effect> <seconds> <out.png>\n".utf8))
            return 2
        }
        let outPath = arguments[4]

        var settings = AppSettings()
        settings.effect = effect
        settings.background = .gradient
        settings.showTitle = false

        var session = Session.demo(settings: settings)
        session.isPlaying = false
        session.position = time
        session.anchor = Date()

        let view = LyricsStage(session: session)
            .frame(width: 1400, height: 880)
            .background(Color.black)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        guard let cgImage = renderer.cgImage else {
            FileHandle.standardError.write(Data("render failed\n".utf8))
            return 1
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let data = rep.representation(using: .png, properties: [:]) else { return 1 }
        do {
            try data.write(to: URL(fileURLWithPath: outPath))
            print("wrote \(outPath)")
            return 0
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            return 1
        }
    }
}
