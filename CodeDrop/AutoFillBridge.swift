import AuthenticationServices
import Foundation

/// Synchronizes recent captured verification codes into the shared Keychain store
/// and the system `ASCredentialIdentityStore` for zero-clipboard iOS AutoFill.
enum AutoFillBridge: Sendable {
    private static let maxStoredRecords = 20

    static func isEnabled() async -> Bool {
        let state = await ASCredentialIdentityStore.shared.state()
        return state.isEnabled
    }

    static func sync(history: [CapturedCode]) async {
        let records: [AutoFillCodeRecord] = history
            .lazy
            .filter { $0.dismissed != true }
            .prefix(maxStoredRecords)
            .map { code in
                AutoFillCodeRecord(
                    id: code.id,
                    value: code.value,
                    service: code.service,
                    displayOrigin: code.displayOrigin,
                    receivedAt: code.receivedAt,
                    expiresAt: code.expiresAt,
                    domains: resolvedDomains(for: code)
                )
            }

        AutoFillCodeStore.save(records)

        let state = await ASCredentialIdentityStore.shared.state()
        guard state.isEnabled else { return }

        let now = Date.now
        let identities = buildIdentities(from: records, at: now)
        do {
            try await ASCredentialIdentityStore.shared.replaceCredentialIdentities(identities)
        } catch {
            // Ignore transient store-busy / disabled races; Keychain records remain up to date.
        }
    }

    static func clear() async {
        AutoFillCodeStore.clear()

        let state = await ASCredentialIdentityStore.shared.state()
        guard state.isEnabled else { return }

        do {
            try await ASCredentialIdentityStore.shared.removeAllCredentialIdentities()
        } catch {
            // Ignore transient store errors on cleanup.
        }
    }

    private static func resolvedDomains(for code: CapturedCode) -> [String] {
        var domains: [String] = []
        if let explicit = code.domain {
            for domain in ServiceDomainCatalog.domains(for: explicit) where !domains.contains(domain) {
                domains.append(domain)
            }
        }
        for domain in ServiceDomainCatalog.domains(for: code.service) where !domains.contains(domain) {
            domains.append(domain)
        }
        return domains
    }

    private static func buildIdentities(
        from records: [AutoFillCodeRecord],
        at now: Date
    ) -> [ASOneTimeCodeCredentialIdentity] {
        var identities: [ASOneTimeCodeCredentialIdentity] = []
        var registeredDomains: Set<String> = []
        var registeredFallbackLabels: Set<String> = []

        for record in records where record.isActive(at: now) {
            let validDomains = record.domains.filter { ServiceDomainCatalog.isValidDomain($0) }

            if !validDomains.isEmpty {
                for domain in validDomains where !registeredDomains.contains(domain) {
                    registeredDomains.insert(domain)
                    let serviceIdentifier = ASCredentialServiceIdentifier(identifier: domain, type: .domain)
                    identities.append(
                        ASOneTimeCodeCredentialIdentity(
                            serviceIdentifier: serviceIdentifier,
                            label: record.providerLabel,
                            recordIdentifier: record.id
                        )
                    )
                }
            } else if record.hasResolvedProvider {
                let label = record.providerLabel
                let key = label.lowercased()
                guard !registeredFallbackLabels.contains(key) else { continue }
                registeredFallbackLabels.insert(key)

                let fallback = ASCredentialServiceIdentifier(
                    identifier: ServiceDomainCatalog.fallbackDomain,
                    type: .domain
                )
                identities.append(
                    ASOneTimeCodeCredentialIdentity(
                        serviceIdentifier: fallback,
                        label: label,
                        recordIdentifier: record.id
                    )
                )
            }
        }

        return identities
    }
}
