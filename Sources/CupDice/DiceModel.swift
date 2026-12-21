import SwiftUI
import UIKit
import AVFoundation
import CoreMotion

@MainActor
final class DiceModel: ObservableObject {
    @Published private(set) var listening = false
    @Published private(set) var ready = false
    @Published private(set) var leveling = false
    @Published private(set) var angle: Double?
    @Published private(set) var busy = false
    @Published private(set) var score = Score()
    @Published private(set) var features: RollFeatures?
    @Published private(set) var guess: Guess?
    @Published private(set) var demo = false
    @Published private(set) var actual: Int?
    @Published var note: String?

    private let microphone = RollMicrophone()
    private let motion = CMMotionManager()
    private var timer: Task<Void, Never>?
    private var request: Task<Void, Never>?
    var pending: Bool { guess != nil && actual == nil }

    func checkLevel() {
        guard !listening, !leveling, !busy, UIApplication.shared.applicationState == .active else { return }
        guard motion.isAccelerometerAvailable else {
            note = "Акселерометр недоступен."
            return
        }
        note = nil
        angle = nil
        leveling = true
        motion.accelerometerUpdateInterval = 0.05
        motion.startAccelerometerUpdates()
        timer = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(750)) } catch { return }
            guard let self, self.leveling else { return }
            if let a = self.motion.accelerometerData?.acceleration {
                self.angle = atan2(hypot(a.x, a.y), abs(a.z)) * 180 / .pi
            } else { self.note = "Нет данных о наклоне." }
            self.motion.stopAccelerometerUpdates()
            self.leveling = false
        }
    }

    func start() {
        guard !listening, !leveling, !busy, !pending,
              UIApplication.shared.applicationState == .active else { return }
        switch AVAudioApplication.shared.recordPermission {
        case .granted: break
        case .undetermined:
            Task {
                let allowed = await AVAudioApplication.requestRecordPermission()
                note = allowed ? "Доступ разрешён. Нажмите Start ещё раз." : "Разрешите микрофон в Настройках iOS."
            }
            return
        default:
            note = "Разрешите микрофон в Настройках iOS."
            return
        }
        resetRound()
        listening = true
        ready = false
        do { try microphone.start() }
        catch {
            listening = false
            note = error.localizedDescription
            return
        }
        timer = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(600))
                self?.ready = true
                try await Task.sleep(for: .milliseconds(9400))
            } catch { return }
            self?.cancel()
            self?.note = "Лимит 10 секунд. Микрофон выключен, данные не отправлены."
        }
    }

    func stop(using settings: Settings) {
        guard listening else { return }
        timer?.cancel()
        let bins = microphone.stop()
        listening = false
        ready = false
        do {
            let current = try RollFeatures.analyze(bins)
            features = current
            let input = RollInput(current: current, history: score.history)
            let client = try settings.client()
            demo = client.offline
            busy = true
            request = Task {
                defer { if !Task.isCancelled { busy = false } }
                do {
                    let result = try await client.predict(input)
                    try Task.checkCancellation()
                    guess = result
                } catch { if !Task.isCancelled { note = error.localizedDescription } }
            }
        } catch { note = error.localizedDescription }
    }

    func record(face: Int) {
        guard pending, let features, let guess, (1...6).contains(face) else { return }
        actual = face
        score.record(features, guess: guess, actual: face)
        note = face == guess.face ? "Попадание! Выпало \(face)." : "Выпало \(face). Попробуйте ещё раз."
    }

    func cancel() {
        timer?.cancel()
        timer = nil
        if listening { microphone.stop() }
        if leveling { motion.stopAccelerometerUpdates() }
        leveling = false
        listening = false
        ready = false
        request?.cancel()
        request = nil
        busy = false
    }

    func resetRound() {
        cancel()
        guess = nil
        features = nil
        actual = nil
        note = nil
    }

    func resetScore() {
        resetRound()
        score = Score()
    }
}
