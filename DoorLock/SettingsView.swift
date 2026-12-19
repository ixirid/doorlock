import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var showAdd = false
    @State private var showAddCard = false
    @State private var newAdmin = ""

    private var adminValid: Bool { newAdmin.count == 4 && newAdmin.allSatisfy(\.isNumber) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Дверь") {
                    Stepper(value: $store.openSeconds, in: 1...60, step: 1) {
                        Text("Время открытия: \(Int(store.openSeconds)) с")
                    }
                    Toggle("Автоскан карты при запуске", isOn: $store.autoScan)
                }
                Section("Админ-код") {
                    SecureField("Новый 4-значный код", text: $newAdmin).keyboardType(.numberPad)
                    Button("Сменить админ-код") {
                        store.adminCode = newAdmin
                        newAdmin = ""
                    }.disabled(!adminValid)
                }
                Section("Коды доступа") {
                    if store.codes.isEmpty {
                        Text("Пока нет кодов").foregroundStyle(.secondary)
                    }
                    ForEach(store.codes) { c in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.name).font(.headline)
                            Text(c.summary).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { store.codes.remove(atOffsets: $0) }
                    Button("Добавить код") { showAdd = true }
                    Button("Добавить NFC-карту") { showAddCard = true }
                }
            }
            .navigationTitle("Настройки")
            .sheet(isPresented: $showAddCard) { AddCodeView(card: true).environmentObject(store) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
            .sheet(isPresented: $showAdd) { AddCodeView().environmentObject(store) }
        }
    }
}

struct AddCodeView: View {
    var card = false
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var reader = NFCReader()
    @State private var uid: String?
    @State private var name = ""
    @State private var code = ""
    @State private var maxUses = 0
    @State private var hasExpiry = false
    @State private var expiry = Date().addingTimeInterval(86400)

    private var canSave: Bool {
        if card { return uid != nil && !store.codes.contains { $0.uid == uid } }
        return code.count == 4 && code != store.adminCode && !store.codes.contains { $0.code == code && $0.uid == nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(card ? "Имя (например, Банковская)" : "Имя (например, Курьер)", text: $name)
                if card {
                    Button(uid == nil ? "Приложить карту к телефону" : "Карта …\(uid!.suffix(4)) считана (ещё раз?)") {
                        reader.onError = { _ in }
                        reader.start { uid = $0 }
                    }
                } else {
                    TextField("Код (4 цифры)", text: $code)
                        .keyboardType(.numberPad)
                        .onChange(of: code) { v in code = String(v.filter(\.isNumber).prefix(4)) }
                }
                Section("Лимиты") {
                    Stepper(maxUses == 0 ? "Использований: без лимита" : "Использований: \(maxUses)",
                            value: $maxUses, in: 0...999)
                    Toggle("Ограничить по дате", isOn: $hasExpiry)
                    if hasExpiry { DatePicker("Действует до", selection: $expiry) }
                }
            }
            .navigationTitle(card ? "Новая карта" : "Новый код")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        store.codes.append(AccessCode(name: name.isEmpty ? "Без имени" : name,
                                                      code: card ? "" : code, maxUses: maxUses,
                                                      expiresAt: hasExpiry ? expiry : nil,
                                                      uid: card ? uid : nil))
                        dismiss()
                    }.disabled(!canSave)
                }
            }
        }
    }
}
