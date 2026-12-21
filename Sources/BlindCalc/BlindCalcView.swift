import SwiftUI

struct BlindCalcView: View {
    @State private var calculator = CalculatorState()
    @State private var hideDisplay = false

    var body: some View {
        Page(number: "", title: "BlindCalc",
             hint: "Калькулятор с цифровой клавиатурой 3×4. Выберите действие отдельно от цифр.") {
            VStack(alignment: .trailing, spacing: 10) {
                Text(hideDisplay ? " " : calculator.expression)
                    .font(.subheadline.monospaced()).foregroundStyle(.secondary)
                Text(hideDisplay ? "•••" : calculator.display)
                    .font(.system(size: 42, weight: .medium, design: .monospaced))
                    .foregroundStyle(calculator.error ? Palette.gold : Palette.mint)
                    .lineLimit(1).minimumScaleFactor(0.35)
                    .accessibilityLabel(hideDisplay ? "Дисплей скрыт" : calculator.display)
                Button {
                    hideDisplay.toggle()
                } label: {
                    Label(hideDisplay ? "Показать" : "Скрыть", systemImage: hideDisplay ? "eye" : "eye.slash")
                        .font(.footnote.weight(.semibold))
                }
            }
            .panel()
            utilityRow
            keypad
            HStack(spacing: 8) {
                ForEach(CalcOperation.allCases, id: \.self) { operation in
                    Button { calculator.select(operation) } label: {
                        Text(operation.rawValue)
                            .font(.title2.bold())
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(calculator.operation == operation ? Palette.background : Palette.mint)
                            .background(calculator.operation == operation ? Palette.mint : Palette.card,
                                        in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain)
                }
                Button { calculator.decimal() } label: {
                    Text(",").font(.title2.bold())
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain)
            }
            PrimaryAction(title: "=", icon: "equal.circle.fill") { calculator.equals() }
            if calculator.completed && !calculator.error && !hideDisplay {
                ShareLink(item: calculator.display) {
                    Label("Поделиться результатом", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            Text("Вычисления выполняются последовательно. Камера, микрофон и сеть в этом режиме не используются. Результат можно открыть или добровольно передать через меню iOS.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var utilityRow: some View {
        HStack(spacing: 8) {
            utility("C") { calculator.clear() }
            utility("±") { calculator.changeSign() }
            utility("%") { calculator.percent() }
            Button {
                calculator.backspace()
            } label: {
                Image(systemName: "delete.left")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Удалить цифру")
        }
    }

    private func utility(_ title: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).font(.headline.monospacedDigit())
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain)
    }

    private var keypad: some View {
        HStack {
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: 18) {
                        ForEach(0..<3, id: \.self) { column in
                            if row == 3 && column != 1 {
                                Color.clear.frame(width: 62, height: 62).accessibilityHidden(true)
                            } else {
                                key(row == 3 ? 0 : row * 3 + column + 1)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func key(_ digit: Int) -> some View {
        Button { calculator.digit(digit) } label: {
            Text(String(digit))
                .font(.system(size: 27, weight: .semibold, design: .monospaced))
                .frame(width: 62, height: 62)
                .foregroundStyle(Palette.mint)
                .background(Palette.card, in: Circle())
                .overlay { Circle().strokeBorder(Palette.mint.opacity(0.45), lineWidth: 1.5) }
        }.buttonStyle(.plain)
    }
}
