import AppKit
import CoreMedia
import ScreenCaptureKit

/// Listens to the Mac's audio output and picks out bass hits.
/// Players do not report beat times, so the sound itself is measured.
final class BeatMonitor: NSObject, ObservableObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    /// Shown in Settings when listening fails. Changed on the main thread only.
    @Published private(set) var problem: String?

    private let queue = DispatchQueue(label: "LyricDreams.beat")
    private let lock = NSLock()
    private var stream: SCStream?
    private var wanted = false
    private var generation = 0
    private var lastBeat: TimeInterval = 0

    // Used only on `queue`.
    private var low: Float = 0
    private var average: Float = 0

    /// Seconds since the last beat.
    var age: Double {
        let last = lock.withLock { lastBeat }
        return ProcessInfo.processInfo.systemUptime - last
    }

    /// 1 right on a beat, fading towards 0 afterwards.
    var pulse: Double { exp(-age * 6) }

    func start() {
        let id: Int? = lock.withLock {
            guard !wanted else { return nil }
            wanted = true
            generation += 1
            return generation
        }
        guard let id else { return }
        Task { await open(id) }
    }

    func stop() {
        let old: SCStream? = lock.withLock {
            wanted = false
            generation += 1
            defer { stream = nil }
            return stream
        }
        report(nil)
        Task { try? await old?.stopCapture() }
    }

    private func open(_ id: Int) async {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let display = content.displays.first else { throw CocoaError(.featureUnsupported) }

            let config = SCStreamConfiguration()
            config.capturesAudio = true
            config.excludesCurrentProcessAudio = true
            config.sampleRate = 48_000
            config.channelCount = 1
            // Video is not wanted, so keep it as small and slow as possible.
            config.width = 2
            config.height = 2
            config.minimumFrameInterval = CMTime(value: 1, timescale: 1)

            let filter = SCContentFilter(display: display, excludingWindows: [])
            let new = SCStream(filter: filter, configuration: config, delegate: self)
            try new.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
            try new.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            try await new.startCapture()

            let keep = lock.withLock { () -> Bool in
                guard wanted, generation == id else { return false }
                stream = new
                return true
            }
            if keep { report(nil) } else { try? await new.stopCapture() }
        } catch {
            guard lock.withLock({ generation == id }) else { return }
            report("Cannot hear the music. Allow LyricDreams in System Settings › Privacy & Security › Screen & System Audio Recording, then quit and reopen it.")
        }
    }

    private func report(_ text: String?) {
        DispatchQueue.main.async { self.problem = text }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.withLock {
            self.stream = nil
            wanted = false
        }
        report("Listening stopped. Turn the beat option off and on again.")
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio else { return }
        try? sampleBuffer.withAudioBufferList { list, _ in
            guard let buffer = list.first, let data = buffer.mData else { return }
            let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
            guard count > 0 else { return }
            let samples = data.assumingMemoryBound(to: Float.self)

            // Low pass near 150 Hz, then measure how strong the bass is.
            var sum: Float = 0
            for i in 0..<count {
                low += 0.0195 * (samples[i] - low)
                sum += low * low
            }
            let energy = sum / Float(count)
            let now = ProcessInfo.processInfo.systemUptime
            if energy > average * 1.4, energy > 0.000_001 {
                lock.withLock {
                    if now - lastBeat > 0.22 { lastBeat = now }
                }
            }
            average += 0.05 * (energy - average)
        }
    }
}
