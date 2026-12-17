import Accelerate
import Combine
import ScreenCaptureKit

/// ScreenCaptureKit delivers system output only. No microphone, screen output or recording files.
@MainActor
final class AudioMeter: ObservableObject {
    @Published private(set) var bands = [Double](repeating: 0, count: 16)
    @Published private(set) var error: String?
    private var stream: SCStream?
    private var sink: SpectrumSink?
    private var startup: Task<Void, Never>?

    func start() {
        guard startup == nil, stream == nil else { return }
        error = nil
        startup = Task { [self] in
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
                try Task.checkCancellation()
                guard let display = content.displays.first else { throw CocoaError(.featureUnsupported) }
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let configuration = SCStreamConfiguration()
                configuration.width = 2
                configuration.height = 2
                configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
                configuration.capturesAudio = true
                configuration.sampleRate = 48000
                configuration.channelCount = 1
                configuration.excludesCurrentProcessAudio = true
                let sink = SpectrumSink()
                sink.update = { [weak self, weak sink] values in
                    guard let self, let sink, self.sink === sink else { return }
                    if let values { self.bands = values }
                    else { self.stop(); self.error = "Audio capture stopped. Start Music again to reconnect." }
                }
                let capture = SCStream(filter: filter, configuration: configuration, delegate: sink)
                try capture.addStreamOutput(sink, type: .audio, sampleHandlerQueue: sink.queue)
                self.sink = sink
                try await capture.startCapture()
                guard !Task.isCancelled else { try? await capture.stopCapture(); return }
                stream = capture
                startup = nil
            } catch {
                guard !Task.isCancelled else { return }
                stop()
                self.error = "Music needs Screen & System Audio Recording access. Allow F75 in Privacy & Security and reopen it."
            }
        }
    }

    func stop() {
        startup?.cancel()
        startup = nil
        if let stream { Task { try? await stream.stopCapture() } }
        stream = nil
        sink = nil
        bands = Array(repeating: 0, count: 16)
        error = nil
    }
}

private final class SpectrumSink: NSObject, SCStreamDelegate, SCStreamOutput {
    let queue = DispatchQueue(label: "F75.audio", qos: .userInitiated)
    var update: (@MainActor ([Double]?) -> Void)?
    private let analyzer = Spectrum()
    private var samples = [Float]()
    private var previous = [Double](repeating: 0, count: 16)

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor in update?(nil) }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid, let block = sampleBuffer.dataBuffer,
              let description = sampleBuffer.formatDescription,
              let format = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mChannelsPerFrame == 1, format.mBitsPerChannel == 32 else { return }
        var buffer = [Float](repeating: 0, count: sampleBuffer.numSamples)
        let status = buffer.withUnsafeMutableBytes { bytes -> OSStatus in
            guard let dest = bytes.baseAddress else { return -1 }
            return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: bytes.count, destination: dest)
        }
        guard status == noErr else { return }
        samples.append(contentsOf: buffer)
        guard samples.count >= Spectrum.size else { return }
        let fresh = analyzer.analyze(Array(samples.suffix(Spectrum.size)))
        samples.removeAll(keepingCapacity: true)
        let values = zip(previous, fresh).map { max($1, $0 * 0.78) }
        previous = values
        Task { @MainActor in update?(values) }
    }
}

/// Convert a short window of mono PCM to logarithmically spaced, normalized frequency bands.
final class Spectrum {
    static let size = 2048
    private let plan = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(size), .FORWARD)
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized,
                                     count: size, isHalfWindow: false)
    private let zeros = [Float](repeating: 0, count: size)
    deinit { if let plan { vDSP_DFT_DestroySetup(plan) } }

    func analyze(_ samples: [Float]) -> [Double] {
        guard let plan, samples.count == Self.size else { return Array(repeating: 0, count: 16) }
        var real = zeros, imaginary = zeros
        let input = vDSP.multiply(window, samples)
        vDSP_DFT_Execute(plan, input, zeros, &real, &imaginary)
        let edges = [1, 2, 3, 4, 6, 9, 14, 21, 31, 46, 68, 101, 150, 224, 334, 498, 744]
        return zip(edges, edges.dropFirst()).map { low, high in
            var peak = 0.0
            for i in low..<high {
                peak = max(peak, hypot(Double(real[i]), Double(imaginary[i])))
            }
            let db = 20 * log10(max(peak * 4 / Double(Self.size), 0.00001))
            return min(1, max(0, (db + 58) / 52))
        }
    }
}
