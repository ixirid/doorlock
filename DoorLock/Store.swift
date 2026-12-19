import Foundation

struct AccessCode: Codable, Identifiable {
    var id = UUID()
    var name: String
    var code: String
    var maxUses: Int = 0          // 0 = без лимита
    var used: Int = 0
    var expiresAt: Date? = nil
    var uid: String? = nil        // NFC-карта

    var isValid: Bool {
        (maxUses == 0 || used < maxUses) && (expiresAt == nil || expiresAt! > Date())
    }

    var summary: String {
        var s = (uid != nil ? "Карта …\(uid!.suffix(4))" : "Код \(code)") + " · " + (maxUses == 0 ? "без лимита" : "\(used)/\(maxUses)")
        if let e = expiresAt { s += " · до " + e.formatted(date: .abbreviated, time: .shortened) }
        if !isValid { s += " · недействителен" }
        return s
    }
}

final class Store: ObservableObject {
    enum Result { case admin, ok, denied }

    @Published var codes: [AccessCode] {
        didSet { if let d = try? JSONEncoder().encode(codes) { UserDefaults.standard.set(d, forKey: "codes") } }
    }
    @Published var adminCode: String {
        didSet { UserDefaults.standard.set(adminCode, forKey: "admin") }
    }
    @Published var autoScan: Bool {
        didSet { UserDefaults.standard.set(autoScan, forKey: "auto") }
    }
    @Published var openSeconds: Double {
        didSet { UserDefaults.standard.set(openSeconds, forKey: "sec") }
    }

    init() {
        let d = UserDefaults.standard
        adminCode = d.string(forKey: "admin") ?? "0000"
        autoScan = d.bool(forKey: "auto")
        openSeconds = d.object(forKey: "sec") as? Double ?? 5
        if let data = d.data(forKey: "codes"),
           let c = try? JSONDecoder().decode([AccessCode].self, from: data) {
            codes = c
        } else {
            codes = []
        }
    }

    func check(_ s: String) -> Result {
        if s == adminCode { return .admin }
        if let i = codes.firstIndex(where: { $0.uid == nil && $0.code == s && $0.isValid }) {
            codes[i].used += 1
            return .ok
        }
        return .denied
    }

    func checkCard(_ uid: String) -> Bool {
        guard let i = codes.firstIndex(where: { $0.uid == uid && $0.isValid }) else { return false }
        codes[i].used += 1
        return true
    }
}
