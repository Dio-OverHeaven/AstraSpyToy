import SwiftUI

struct AirView: View {
    @ObservedObject var model: AirModel
    @ObservedObject var settings: Settings

    var body: some View {
        Page(number: "01", title: "AirWrite",
             hint: "Направьте заднюю камеру на руку. Ведите указательным пальцем в воздухе или над листом. Пишите крупно, по одному знаку.") {
            HStack {
                if model.active {
                    Button("Отмена") { model.cancel() }.buttonStyle(.bordered)
                } else {
                    PrimaryAction(title: "Start", icon: "camera.fill") { model.start() }
                        .disabled(model.busy)
                }
                Button("Clear") { model.clear() }.buttonStyle(.bordered)
                    .controlSize(.large)
            }
            if model.busy { ProgressView("Распознавание…") }
            if let result = model.result {
                VStack(alignment: .leading, spacing: 6) {
                    Text(result.text).font(.title2.bold()).foregroundStyle(Palette.mint)
                    if model.demo { Text("Образец ответа. Распознавание отключено.") }
                    else { Text("Уверенность модели \(result.confidence.formatted(.percent.precision(.fractionLength(0))))") }
                }.panel()
            }
            if let note = model.note { Text(note).foregroundStyle(Palette.gold) }
            HStack {
                Spacer(minLength: 0)
                viewfinder.frame(maxWidth: 315)
                Spacer(minLength: 0)
            }
            Toggle("Зеркальное отражение", isOn: $model.mirror)
                .disabled(model.active || model.busy || !model.points.isEmpty)
            ServiceNote(settings: settings, payload: "только штрихи на белом фоне")
            Text("Камера работает до 30 секунд. Clear стирает линию, сохраняя превью во время съёмки. Отмена завершает сеанс без отправки.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var viewfinder: some View {
        Rectangle().fill(Palette.card)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay {
                if let image = model.image {
                    Image(decorative: image, scale: 1)
                        .resizable().scaleEffect(x: model.mirror ? -1 : 1, y: 1)
                } else if model.points.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "hand.point.up").font(.system(size: 48, weight: .light))
                        Text(model.active ? "Запуск камеры…" : "Камера выключена").font(.callout)
                    }.foregroundStyle(.secondary)
                }
            }
            .overlay {
                let points = model.points
                Canvas { context, size in
                    var path = Path()
                    for (i, p) in points.enumerated() {
                        let spot = CGPoint(x: CGFloat(p.x) * size.width, y: CGFloat(p.y) * size.height)
                        if i == 0 || p.startsStroke { path.move(to: spot) }
                        else { path.addLine(to: spot) }
                        if i == points.count - 1 {
                            let dot = CGRect(x: spot.x - 6, y: spot.y - 6, width: 12, height: 12)
                            context.fill(Path(ellipseIn: dot), with: .color(Palette.gold))
                        }
                    }
                    context.stroke(path, with: .color(.black.opacity(0.6)), lineWidth: 6)
                    context.stroke(path, with: .color(Palette.mint), lineWidth: 3)
                }
                .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 26))
            .overlay { RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.14)) }
    }
}
