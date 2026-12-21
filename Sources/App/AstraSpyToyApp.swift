import SwiftUI
import AVFoundation
import Combine
import UIKit

@main
struct AstraSpyToyApp: App {
    var body: some Scene {
        WindowGroup {
            Stage()
                .preferredColorScheme(.dark)
                .tint(Palette.mint)
        }
    }
}

private enum Mode: Hashable {
    case air, calculator, dice
}

struct Stage: View {
    @StateObject private var settings = Settings()
    @StateObject private var air = AirModel()
    @StateObject private var dice = DiceModel()
    @Environment(\.scenePhase) private var phase
    @State private var mode = Mode.air
    @State private var showSettings = false

    private var recording: Bool { air.active || dice.listening || dice.leveling }

    private func interrupt() {
        air.cancel()
        dice.cancel()
    }

    var body: some View {
        NavigationStack {
            TabView(selection: Binding(get: { mode }, set: { next in
                if next != mode { interrupt(); mode = next }
            })) {
                AirView(model: air, settings: settings)
                    .tabItem { Label("AirWrite", systemImage: "scribble.variable") }.tag(Mode.air)
                BlindCalcView()
                    .tabItem { Label("BlindCalc", systemImage: "circle.grid.3x3.fill") }.tag(Mode.calculator)
                DiceView(model: dice, settings: settings)
                    .tabItem { Label("Cup Dice", systemImage: "die.face.5") }.tag(Mode.dice)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if air.active {
                    LiveBanner(title: "Камера • " + (air.tracking ? "Вижу палец" : "Ищу руку"),
                               action: "Stop") { air.stop(using: settings) }
                } else if dice.listening {
                    LiveBanner(title: dice.ready ? "Микрофон • Бросайте" : "Микрофон • Тишина",
                               action: "Stop") { dice.stop(using: settings) }
                } else if dice.leveling {
                    LiveBanner(title: "Измерение наклона", action: "Отмена") { dice.cancel() }
                }
            }
            .navigationTitle("Astra Spy Toy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(mode == .calculator ? "ЛОКАЛЬНО" : (settings.hasKey ? "API" : "ДЕМО"))
                        .font(.caption2.bold().monospaced()).tracking(1.2)
                        .foregroundStyle(Palette.mint)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        settings.refresh()
                        showSettings = true
                    } label: { Label("Settings", systemImage: "gearshape") }
                    .disabled(recording || air.busy || dice.busy)
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView(settings: settings) }
        }
        .onChange(of: phase) { _, value in
            if value != .active { interrupt() } else { settings.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            interrupt()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: DispatchQueue.main)) { _ in
            if dice.listening { dice.cancel(); dice.note = "Запись прервана системой." }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.wasInterruptedNotification).receive(on: DispatchQueue.main)) { _ in
            if air.active { air.cancel(); air.note = "Камера прервана системой." }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification).receive(on: DispatchQueue.main)) { _ in
            if air.active { air.cancel(); air.note = "Ошибка камеры. Попробуйте снова." }
        }
        .onDisappear { interrupt() }
    }
}
