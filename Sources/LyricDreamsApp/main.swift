import AppKit

let arguments = CommandLine.arguments

if arguments.count > 2 && arguments[1] == "--render" {
    exit(MainActor.assumeIsolated { RenderCLI.run(arguments: arguments) })
}

if arguments.count > 2 && arguments[1] == "--lyrics" {
    let title = arguments.count > 2 ? arguments[2] : ""
    let artist = arguments.count > 3 ? arguments[3] : ""
    exit(RenderCLI.lyricsTest(title: title, artist: artist))
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    application.setActivationPolicy(.accessory)
    application.run()
}
