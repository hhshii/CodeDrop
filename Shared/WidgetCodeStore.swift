import Foundation
import Security

struct WidgetCodeItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let value: String
    let service: String?
    let displayOrigin: String
    let receivedAt: Date
    let expiresAt: Date

    var groupedValue: String {
        guard value.count >= 6 else { return value }
        let split = value.index(value.startIndex, offsetBy: value.count / 2)
        return "\(value[..<split]) \(value[split...])"
    }
}

struct WidgetCodeSnapshot: Codable, Equatable, Sendable {
    var codes: [WidgetCodeItem] = []
    var latestShortcutService: String? = nil
    var latestShortcutDate: Date? = nil
    var copiedCodeID: String? = nil
    var copiedUntil: Date? = nil

    func activeCodes(at date: Date) -> [WidgetCodeItem] {
        codes.filter { $0.expiresAt > date }
    }

    func isCopied(_ id: String, at date: Date) -> Bool {
        copiedCodeID == id && (copiedUntil.map { $0 > date } ?? false)
    }
}

/// Hardware-encrypted shared snapshot stored in the shared Keychain access group
/// (`$(AppIdentifierPrefix)app.fawen.codedrop.shared`) between CodeDrop and CodeDropActivity.
enum WidgetCodeStore {
    private static let service = "app.fawen.codedrop.widget-snapshot"
    private static let account = "latest"

    static func load() -> WidgetCodeSnapshot {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let snapshot = try? JSONDecoder().decode(WidgetCodeSnapshot.self, from: data) else {
            return WidgetCodeSnapshot()
        }
        return snapshot
    }

    static func save(_ snapshot: WidgetCodeSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            for (key, value) in attributes {
                addQuery[key] = value
            }
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }
}
