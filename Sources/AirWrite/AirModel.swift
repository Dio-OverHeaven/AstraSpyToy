import AVFoundation
import SwiftUI
import UIKit

@MainActor
final class AirModel: ObservableObject {
    @Published private(set) var image: CGImage?
    @Published private(set) var points: [InkPoint] = []
    @Published private(set) var tracking = false
    @Published private(set) var active = false
    @Published private(set) var busy = false
    @Published private(set) var result: WritingReply?
    @Published private(set) var demo = false
    @Published var note: String?
    @Published var mirror = false
    private var camera: HandCamera?
    private var token = UUID()
    private var lastTime: Double?
    private var timeout: Task<Void, Never>?
    private var request: Task<Void, Never>?

    func start() {
        guard !active, !busy, UIApplication.shared.applicationState == .active else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            Task {
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                note = granted ? "Доступ разрешён. Нажмите Start ещё раз." : "Разрешите камеру в Настройках iOS."
            }
            return
        default:
            note = "Разрешите камеру в Настройках iOS."
            return
        }
        clear()
        active = true
        let id = token
        let source = HandCamera { [weak self] frame in
            guard let self, self.token == id, self.active else { return }
            self.process(frame)
        }
        camera = source
        source.start { [weak self] message in
            guard let self, self.token == id else { return }
            self.cancel()
            self.note = message
        }
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            guard let self, self.token == id else { return }
            self.cancel()
            self.note = "Лимит 30 секунд. Камера выключена, рисунок не отправлен."
        }
    }

    private func process(_ frame: HandFrame) {
        image = frame.image
        tracking = frame.tip != nil
        guard let tip = frame.tip else { return }
        let gap = lastTime.map { frame.time - $0 > 0.32 } ?? true
        lastTime = frame.time
        let p = InkPoint(visionX: Double(tip.x), visionY: Double(tip.y),
                         mirror: mirror, startsStroke: gap)
        if let prev = points.last, !gap, hypot(p.x - prev.x, p.y - prev.y) < 0.004 { return }
        points.append(p)
    }

    func clear() {
        request?.cancel()
        request = nil
        busy = false
        lastTime = nil
        points = []
        result = nil
        note = nil
    }

    func cancel() {
        token = UUID()
        timeout?.cancel()
        timeout = nil
        camera?.stop()
        camera = nil
        active = false
        tracking = false
        image = nil
        clear()
    }

    func stop(using settings: Settings) {
        guard active else { return }
        let ink = points
        cancel()
        points = ink
        do {
            let jpeg = try InkRenderer.jpeg(ink)
            let client = try settings.client()
            demo = client.offline
            busy = true
            request = Task {
                defer { if !Task.isCancelled { busy = false } }
                do {
                    let reply = try await client.readWriting(jpeg: jpeg)
                    try Task.checkCancellation()
                    result = reply
                } catch { if !Task.isCancelled { note = error.localizedDescription } }
            }
        } catch { note = error.localizedDescription }
    }
}
