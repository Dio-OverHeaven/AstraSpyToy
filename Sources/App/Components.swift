import SwiftUI

enum Palette {
    static let mint = Color(red: 0.41, green: 0.94, blue: 0.79)
    static let background = Color(red: 0.042, green: 0.057, blue: 0.091)
    static let card = Color(red: 0.09, green: 0.116, blue: 0.17)
    static let gold = Color(red: 1.0, green: 0.80, blue: 0.43)
}

struct LiveBanner: View {
    let title: String
    let action: String
    let tapped: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "record.circle.fill").symbolRenderingMode(.monochrome)
            Text(title).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action, action: tapped)
                .font(.headline)
                .padding(.horizontal, 15).frame(minHeight: 40)
                .background(.white, in: Capsule())
                .foregroundStyle(.black)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.vertical, 7)
        .background(Color(red: 0.67, green: 0.06, blue: 0.16))
        .accessibilityElement(children: .contain)
    }
}

struct Page<Content: View>: View {
    let number: String
    let title: String
    let hint: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if !number.isEmpty { Text(number).font(.callout.bold().monospaced()).foregroundStyle(Palette.mint) }
                    Text(title).font(.largeTitle.bold()).minimumScaleFactor(0.75)
                }
                Text(hint).font(.subheadline).foregroundStyle(.secondary)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Palette.background.ignoresSafeArea())
        .scrollIndicators(.hidden)
    }
}

extension View {
    func panel() -> some View {
        self.padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

struct PrimaryAction: View {
    let title: String
    let icon: String
    let run: () -> Void

    var body: some View {
        Button(action: run) {
            Label(title, systemImage: icon)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.borderedProminent)
        .foregroundStyle(Palette.background)
        .buttonBorderShape(.capsule)
    }
}

struct ServiceNote: View {
    @ObservedObject var settings: Settings
    let payload: String

    var body: some View {
        Group {
            if let issue = settings.problem { Text(issue).foregroundStyle(Palette.gold) }
            else if settings.hasKey {
                let host = URL(string: settings.address)?.host ?? settings.address
                Text("По Stop на \(host) отправятся \(payload).")
            } else {
                Text("Без ключа включено демо. Данные не отправляются.")
            }
        }
        .font(.footnote).foregroundStyle(.secondary)
    }
}
