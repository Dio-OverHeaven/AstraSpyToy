import AVFoundation
import Foundation

// Only the audio callback mutates the partial bin. NSLock also protects snapshots
// on Stop. The callback never waits for a snapshot and never writes PCM to disk.
private final class PeakBins: @unchecked Sendable {
    private let lock = NSLock()
    private var bins: [Float] = []
    private var peak: Float = 0
    private var count = 0
    private let quantum: Int

    init(sampleRate: Double) {
        quantum = max(1, Int((sampleRate / 100).rounded()))
        bins.reserveCapacity(1200)
    }

    func consume(_ buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0], lock.try() else { return }
        defer { lock.unlock() }
        for i in 0..<Int(buffer.frameLength) {
            guard bins.count < 1200 else { return }
            peak = max(peak, abs(channel[i * buffer.stride]))
            count += 1
            if count == quantum {
                bins.append(peak)
                count = 0
                peak = 0
            }
        }
    }

    func snapshot() -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        return bins
    }

    func callback() -> AVAudioNodeTapBlock {
        { [self] buffer, _ in consume(buffer) }
    }
}

@MainActor
final class RollMicrophone {
    private let session = AVAudioSession.sharedInstance()
    private var engine: AVAudioEngine?
    private var levels: PeakBins?

    func start() throws {
        guard engine == nil else { return }
        do {
            try session.setCategory(.record, mode: .measurement, options: [])
            try session.setActive(true)
            let newEngine = AVAudioEngine()
            let node = newEngine.inputNode
            let format = node.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0,
                  format.commonFormat == .pcmFormatFloat32 else {
                throw ToyError.message("Нет доступного микрофона с форматом Float32.")
            }
            let bins = PeakBins(sampleRate: format.sampleRate)
            node.installTap(onBus: 0, bufferSize: 1024, format: format, block: bins.callback())
            engine = newEngine
            levels = bins
            newEngine.prepare()
            try newEngine.start()
        } catch {
            _ = stop()
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }
    }

    @discardableResult
    func stop() -> [Float] {
        guard let engine else { return [] }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        self.engine = nil
        let result = levels?.snapshot() ?? []
        levels = nil
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        return result
    }
}
