import SwiftUI
import Security

private enum Vault {
    private static func query(_ endpoint: Endpoint) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "AstraSpyToy.API",
            kSecAttrAccount as String: endpoint.url.absoluteString,
            kSecAttrSynchronizable as String: false
        ]
    }

    private static func check(_ code: OSStatus) throws {
        guard code == errSecSuccess else {
            throw ToyError.message("Ошибка Keychain (\(code)). Проверьте подпись приложения.")
        }
    }

    static func get(_ endpoint: Endpoint) throws -> String? {
        var q = query(endpoint)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = item as? Data, let key = String(data: data, encoding: .utf8) else {
            throw ToyError.message("Не удалось прочитать ключ.")
        }
        return key
    }

    static func put(_ value: String, for endpoint: Endpoint) throws {
        let q = query(endpoint)
        let fields: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let code = SecItemUpdate(q as CFDictionary, fields as CFDictionary)
        if code == errSecItemNotFound {
            try check(SecItemAdd(q.merging(fields) { _, rhs in rhs } as CFDictionary, nil))
        } else { try check(code) }
    }

    static func erase(_ endpoint: Endpoint) throws {
        let code = SecItemDelete(query(endpoint) as CFDictionary)
        if code != errSecItemNotFound { try check(code) }
    }
}

@MainActor
final class Settings: ObservableObject {
    @Published private(set) var address = UserDefaults.standard.string(forKey: "endpoint") ?? Endpoint.defaultURL
    @Published private(set) var model = UserDefaults.standard.string(forKey: "model") ?? Endpoint.defaultModel
    @Published private(set) var hasKey = false
    @Published private(set) var problem: String?

    private var endpoint: Endpoint {
        get throws { try Endpoint(address: address, model: model) }
    }

    init() { refresh() }

    func refresh() {
        do {
            hasKey = try Vault.get(endpoint) != nil
            problem = nil
        } catch {
            hasKey = false
            problem = error.localizedDescription
        }
    }

    func client() throws -> AstraAPIClient {
        let current = try endpoint
        return AstraAPIClient(endpoint: current, key: try Vault.get(current))
    }

    func save(address: String, model: String, key: String) throws {
        let target = try Endpoint(address: address, model: model)
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: { $0.isNewline }) else {
            throw ToyError.message("Ключ должен состоять из одной строки.")
        }
        if !trimmed.isEmpty { try Vault.put(trimmed, for: target) }
        self.address = target.url.absoluteString
        self.model = target.model
        UserDefaults.standard.set(self.address, forKey: "endpoint")
        UserDefaults.standard.set(self.model, forKey: "model")
        refresh()
    }

    func removeKey() throws {
        try Vault.erase(endpoint)
        refresh()
    }
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var model = ""
    @State private var key = ""
    @State private var error: String?
    @State private var confirmDeletion = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Base URL").font(.caption).foregroundStyle(.secondary)
                    TextField("https://…/v1/chat/completions", text: $address, axis: .vertical)
                        .keyboardType(.URL)
                    Text("Model ID").font(.caption).foregroundStyle(.secondary)
                    TextField("Model ID", text: $model)
                    SecureField("API Key", text: $key).privacySensitive()
                } header: {
                    Text("Chat Completions")
                } footer: {
                    Text("Ключ хранится в Keychain отдельно для каждого адреса. Пустое поле оставляет прежний ключ этого адреса. Выбирайте доверенный сервер. Для AirWrite нужна модель с поддержкой изображений.")
                }
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)

                Section("Сохранённое подключение") {
                    Text(settings.address).font(.footnote)
                    Text(settings.hasKey ? "Ключ сохранён" : "Демо без сети")
                    if settings.hasKey {
                        Button("Удалить ключ этого адреса", role: .destructive) { confirmDeletion = true }
                    }
                    if let message = error ?? settings.problem { Text(message).foregroundStyle(.red) }
                }
                Section("Передача данных") {
                    Text("При наличии ключа Stop отправляет рисунок AirWrite или числовые признаки броска и до 20 прошлых результатов. Кадры и звук остаются на устройстве. BlindCalc работает локально.")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        do {
                            try settings.save(address: address, model: model, key: key)
                            key = ""
                            dismiss()
                        } catch { self.error = error.localizedDescription }
                    }
                }
            }
            .onAppear { address = settings.address; model = settings.model }
            .onDisappear { key = "" }
            .confirmationDialog("Удалить сохранённый ключ?", isPresented: $confirmDeletion) {
                Button("Удалить", role: .destructive) {
                    do { try settings.removeKey(); key = "" }
                    catch { self.error = error.localizedDescription }
                }
            }
        }
    }
}
