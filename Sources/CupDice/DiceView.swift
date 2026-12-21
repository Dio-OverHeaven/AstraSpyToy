import SwiftUI

struct DiceView: View {
    @ObservedObject var model: DiceModel
    @ObservedObject var settings: Settings
    @State private var confirmReset = false

    var body: some View {
        Page(number: "03", title: "Cup Dice Lab",
             hint: "Игровой анализ акустики и вероятностей. Чашка скрывает грань. По звуку нельзя надёжно узнать результат честного броска.") {
            HStack {
                Label("Попадания", systemImage: "scope")
                Spacer()
                Text("\(model.score.hits) / \(model.score.rounds)")
                    .font(.title2.bold().monospacedDigit()).foregroundStyle(Palette.mint)
            }.panel()

            if model.listening {
                Text(model.ready ? "Когда кубик затихнет, нажмите Stop. Затем накройте его чашкой." : "Секунду тишины для замера фона…")
                    .font(.headline).foregroundStyle(Palette.gold)
                Button("Отмена без отправки") { model.cancel() }.buttonStyle(.bordered)
            } else if model.busy {
                ProgressView("Получаю прогноз…")
                Button("Отменить запрос") { model.cancel() }
            } else if !model.pending {
                PrimaryAction(title: "Start", icon: "mic.fill") { model.start() }
                    .disabled(model.leveling)
            }

            if let note = model.note { Text(note).foregroundStyle(Palette.gold) }
            if let guess = model.guess {
                prediction(guess)
                if model.pending {
                    Text("Какая грань выпала?").font(.headline)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                        ForEach(1...6, id: \.self) { face in
                            Button { model.record(face: face) } label: {
                                Image(systemName: "die.face.\(face).fill")
                                    .font(.system(size: 36)).frame(maxWidth: .infinity, minHeight: 52)
                            }.buttonStyle(.bordered).accessibilityLabel("Выпало \(face)")
                        }
                    }
                    Button("Пропустить без зачёта") { model.resetRound() }
                }
            }
            if let f = model.features {
                VStack(spacing: 8) {
                    LabeledContent("Пики ударов", value: String(f.impacts))
                    LabeledContent("Перекат", value: "\(f.rollMs) мс")
                    LabeledContent("Спад уровня", value: "\(f.decayDB.formatted(.number.precision(.fractionLength(1)))) дБ")
                }.font(.subheadline.monospacedDigit()).panel()
            }
            if !model.listening && !model.busy && !model.pending {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Как играть").font(.headline)
                    Text("Положите iPhone на стол. Нажмите Start и дождитесь «Бросайте». Бросьте кубик рядом с телефоном. После остановки кубика нажмите Stop и накройте его чашкой. Лимит записи — 10 секунд.")
                    if let angle = model.angle {
                        Text("Наклон телефона ≈ \(angle.formatted(.number.precision(.fractionLength(1))))°")
                            .foregroundStyle(Palette.gold)
                    }
                    Button("Проверить наклон стола") { model.checkLevel() }.disabled(model.leveling)
                }.font(.subheadline).panel()
                ServiceNote(settings: settings, payload: "числовые признаки и история до 20 бросков")
                if model.score.rounds > 0 {
                    Button("Очистить счёт и историю", role: .destructive) { confirmReset = true }
                        .disabled(model.leveling)
                }
            }
        }
        .confirmationDialog("Сбросить счёт?", isPresented: $confirmReset) {
            Button("Очистить", role: .destructive) { model.resetScore() }
        }
    }

    private func prediction(_ guess: Guess) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Догадка • \(guess.face)").font(.title2.bold())
            ForEach(1...6, id: \.self) { face in
                let p = guess.probabilities[face - 1]
                HStack {
                    Image(systemName: "die.face.\(face)").font(.title3)
                    ProgressView(value: p, total: 1.0).tint(face == guess.face ? Palette.gold : Palette.mint)
                    Text(p.formatted(.percent.precision(.fractionLength(1))))
                        .font(.footnote.monospacedDigit()).frame(minWidth: 60, alignment: .trailing)
                }
            }
            Text(model.demo ? "Демо. У каждой грани шанс 1/6, догадка случайна." : "Игровая оценка модели. При равенстве максимумов выбор случаен.")
                .font(.footnote).foregroundStyle(.secondary)
        }.panel()
    }
}
