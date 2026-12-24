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

    var hasResolvedProvider: Bool {
        guard let service = service?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return !service.isEmpty
    }

    var providerLabel: String {
        if let service = service?.trimmingCharacters(in: .whitespacesAndNewlines), !service.isEmpty {
            return service
        }
        return displayOrigin
    }

    var formattedTime: String {
        receivedAt.formatted(date: .omitted, time: .shortened)
    }
}

struct WidgetCodeSnapshot: Codable, Equatable, Sendable {
    var codes: [WidgetCodeItem] = []
    var latestShortcutService: String? = nil
    var latestShortcutDate: Date? = nil
    var copiedEventID: String? = nil
    var copiedCodeID: String? = nil
    var copiedAt: Date? = nil
    var copiedUntil: Date? = nil
    var zeroJumpCopyReady: Bool? = nil
    /// Mirrors the app's clipboard setting. The widget extension cannot read the app's UserDefaults.
    var localCopyOnly: Bool? = nil

    func isCopied(_ id: String, at date: Date) -> Bool {
        copiedCodeID == id && (copiedUntil.map { $0 > date } ?? false)
    }
}

struct SharedClipboardRequest: Codable, Equatable, Sendable {
    let id: String
    let codeID: String
    let validUntil: Date
    var createdAt: Date? = nil
    var wasRead = false
}

/// Notifications that drive the user's shortcut automation. The automation hands the title back
/// as plain text, and the notification may have been scheduled before the user changed the app
/// language, so titles are matched against every bundled translation.
enum AutomationNotification: String, CaseIterable, Sendable {
    case copyRequest = "CodeDrop 剪贴板请求"
    case receiveTest = "CodeDrop 收码测试"
    case expiry = "CodeDrop 活动到期"
    case codeReceived = "收到验证码"

    var title: String { Bundle.main.localizedString(forKey: rawValue, value: rawValue, table: nil) }

    func matches(_ title: String) -> Bool {
        title == rawValue || Self.translations[self]?.contains(title) == true
    }

    private static let translations: [Self: Set<String>] = {
        let bundles = Bundle.main.localizations.compactMap { language in
            Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))
        }
        return Dictionary(uniqueKeysWithValues: allCases.map { notification in
            (notification, Set(bundles.map {
                $0.localizedString(forKey: notification.rawValue, value: notification.rawValue, table: nil)
            }))
        })
    }()
}

enum SharedClipboardRequestStore {
    private static let service = "app.fawen.codedrop.clipboard-request"
    private static let account = "pending"

    private static var accessGroup: String? {
        WidgetCodeStore.sharedAccessGroup
    }

    private static func baseQuery(includeAccessGroup: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if includeAccessGroup, let group = accessGroup {
            query[kSecAttrAccessGroup as String] = group
        }
        return query
    }

    static func load() -> SharedClipboardRequest? {
        var query = baseQuery(includeAccessGroup: true)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(SharedClipboardRequest.self, from: data)
    }

    static func save(_ request: SharedClipboardRequest) throws {
        let data = try JSONEncoder().encode(request)
        let query = baseQuery(includeAccessGroup: true)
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
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
            }
        } else if status != errSecSuccess {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    static func clear() {
        SecItemDelete(baseQuery(includeAccessGroup: true) as CFDictionary)
    }
}

/// Hardware-encrypted shared snapshot stored in the shared Keychain access group
/// (`$(AppIdentifierPrefix)app.fawen.codedrop.shared`) between CodeDrop and CodeDropActivity.
enum WidgetCodeStore {
    private static let service = "app.fawen.codedrop.widget-snapshot"
    private static let account = "latest"

    static var sharedAccessGroup: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "CodeDropKeychainAccessGroup") as? String else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("$("),
              !trimmed.hasPrefix("."),
              trimmed != "app.fawen.codedrop.shared" else {
            return nil
        }
        return trimmed
    }

    private static var accessGroup: String? {
        sharedAccessGroup
    }

    private static func baseQuery(includeAccessGroup: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if includeAccessGroup, let group = accessGroup {
            query[kSecAttrAccessGroup as String] = group
        }
        return query
    }

    static func load() -> WidgetCodeSnapshot {
        var query = baseQuery(includeAccessGroup: true)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess,
           let data = result as? Data,
           let snapshot = try? JSONDecoder().decode(WidgetCodeSnapshot.self, from: data) {
            return snapshot
        }

        if status == errSecItemNotFound, accessGroup != nil {
            var legacyQuery = baseQuery(includeAccessGroup: false)
            legacyQuery[kSecReturnData as String] = true
            legacyQuery[kSecMatchLimit as String] = kSecMatchLimitOne

            var legacyResult: CFTypeRef?
            let legacyStatus = SecItemCopyMatching(legacyQuery as CFDictionary, &legacyResult)
            if legacyStatus == errSecSuccess,
               let data = legacyResult as? Data,
               let snapshot = try? JSONDecoder().decode(WidgetCodeSnapshot.self, from: data) {
                save(snapshot)
                return snapshot
            }
        }

        return WidgetCodeSnapshot()
    }

    static func save(_ snapshot: WidgetCodeSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        let query = baseQuery(includeAccessGroup: true)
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

    static func clear() {
        SecItemDelete(baseQuery(includeAccessGroup: true) as CFDictionary)
        if accessGroup != nil {
            SecItemDelete(baseQuery(includeAccessGroup: false) as CFDictionary)
        }
    }
}
