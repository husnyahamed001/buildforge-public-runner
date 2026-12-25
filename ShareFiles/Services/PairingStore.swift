import Foundation

struct TrustedDevice: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let token: String
    let pairedAt: Date
}

@MainActor
final class PairingStore: ObservableObject {
    @Published var trustedDevices: [TrustedDevice] = []

    private let storageKey = "com.husny.sharefiles.trustedDevices.v3"

    init() {
        load()
    }

    func pairDevice(name: String) -> TrustedDevice {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = cleanName.isEmpty ? "My Laptop" : cleanName
        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16)
        let device = TrustedDevice(
            id: UUID().uuidString,
            name: displayName,
            token: String(token),
            pairedAt: Date()
        )
        trustedDevices.removeAll { $0.name.caseInsensitiveCompare(displayName) == .orderedSame }
        trustedDevices.insert(device, at: 0)
        save()
        return device
    }

    func matchingDevice(forToken token: String) -> TrustedDevice? {
        guard !token.isEmpty else { return nil }
        return trustedDevices.first(where: { $0.token == token })
    }

    func revoke(_ device: TrustedDevice) {
        trustedDevices.removeAll { $0.id == device.id }
        save()
    }

    func revokeAll() {
        trustedDevices.removeAll()
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([TrustedDevice].self, from: data) else {
            trustedDevices = []
            return
        }
        trustedDevices = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(trustedDevices) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}
