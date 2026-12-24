import AuthenticationServices
import SwiftUI
import UIKit

@MainActor
final class CredentialProviderViewController: ASCredentialProviderViewController {
    private var hostedController: UIViewController?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AutoFillTheme.canvasUIColor
    }

    // MARK: - ASCredentialProviderViewController

    override func provideCredentialWithoutUserInteraction(for credentialRequest: any ASCredentialRequest) {
        guard credentialRequest.type == .oneTimeCode else {
            cancel(with: .failed)
            return
        }

        let identity = credentialRequest.credentialIdentity
        let resolution = AutoFillCodeStore.resolveAutomaticCredential(
            recordID: identity.recordIdentifier,
            serviceIdentifiers: [identity.serviceIdentifier.identifier],
            at: .now
        )

        switch resolution {
        case .fill(let record):
            complete(with: record.value)
        case .userInteractionRequired:
            cancel(with: .userInteractionRequired)
        }
    }

    override func prepareInterfaceToProvideCredential(for credentialRequest: any ASCredentialRequest) {
        let identity = credentialRequest.credentialIdentity
        presentCodePicker(
            serviceIdentifiers: [identity.serviceIdentifier],
            preferredRecordID: identity.recordIdentifier
        )
    }

    override func prepareOneTimeCodeCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        presentCodePicker(serviceIdentifiers: serviceIdentifiers, preferredRecordID: nil)
    }

    override func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        presentCodePicker(serviceIdentifiers: serviceIdentifiers, preferredRecordID: nil)
    }

    override func prepareInterfaceForUserChoosingTextToInsert() {
        presentCodePicker(serviceIdentifiers: [], preferredRecordID: nil, mode: .textToInsert)
    }

    override func prepareInterfaceForExtensionConfiguration() {
        let records = AutoFillCodeStore.load()
        let activeCount = records.filter { $0.isActive() }.count
        let view = AutoFillConfigurationView(
            storedCount: records.count,
            activeCount: activeCount,
            onDone: { [weak self] in
                self?.extensionContext.completeExtensionConfigurationRequest()
            }
        )
        embed(rootView: view)
    }

    // MARK: - Helpers

    private enum CompletionMode {
        case oneTimeCode
        case textToInsert
    }

    private func presentCodePicker(
        serviceIdentifiers: [ASCredentialServiceIdentifier],
        preferredRecordID: String?,
        mode: CompletionMode = .oneTimeCode
    ) {
        let rawIdentifiers = serviceIdentifiers.map(\.identifier)
        let hosts = ServiceDomainCatalog.normalizedRequestHosts(from: rawIdentifiers)
        let records = AutoFillCodeStore.rankedRecords(
            for: hosts,
            preferredRecordID: preferredRecordID,
            at: .now
        )

        let picker = AutoFillCodePickerView(
            records: records,
            requestHosts: hosts,
            preferredRecordID: preferredRecordID,
            onSelect: { [weak self] record in
                switch mode {
                case .oneTimeCode:
                    self?.complete(with: record.value)
                case .textToInsert:
                    self?.extensionContext.completeRequest(withTextToInsert: record.value)
                }
            },
            onCancel: { [weak self] in
                self?.cancel(with: .userCanceled)
            }
        )
        embed(rootView: picker)
    }

    private func complete(with code: String) {
        let credential = ASOneTimeCodeCredential(code: code)
        extensionContext.completeOneTimeCodeRequest(using: credential, completionHandler: nil)
    }

    private func cancel(with code: ASExtensionError.Code) {
        let error = NSError(domain: ASExtensionErrorDomain, code: code.rawValue)
        extensionContext.cancelRequest(withError: error)
    }

    private func embed<Content: View>(rootView: Content) {
        if let existing = hostedController {
            existing.willMove(toParent: nil)
            existing.view.removeFromSuperview()
            existing.removeFromParent()
            hostedController = nil
        }

        let host = UIHostingController(rootView: rootView)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.view.backgroundColor = AutoFillTheme.canvasUIColor

        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
        hostedController = host
    }
}

// MARK: - DESIGN.md Palette

private enum AutoFillTheme {
    static let canvasUIColor = adaptiveUIColor(0xF2F2F7, 0x000000)

    static let canvas = Color(uiColor: canvasUIColor)
    static let surface = adaptive(0xFFFFFF, 0x1C1C1E)
    static let ink = adaptive(0x111113, 0xF5F5F7)
    static let secondary = adaptive(0x5A5A60, 0x9E9EA6)
    static let actionFill = Color(red: 0 / 255, green: 102 / 255, blue: 214 / 255)
    static let link = adaptive(0x0066D6, 0x47A3FF)
    static let soft = adaptive(0xE6F1FF, 0x132B4A)
    static let successText = adaptive(0x156E3B, 0x42D97B)
    static let hairline = ink.opacity(0.08)

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: adaptiveUIColor(light, dark))
    }

    private static func adaptiveUIColor(_ light: UInt32, _ dark: UInt32) -> UIColor {
        UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        }
    }
}

// MARK: - Picker View

private struct AutoFillCodePickerView: View {
    let records: [AutoFillCodeRecord]
    let requestHosts: [String]
    let preferredRecordID: String?
    let onSelect: (AutoFillCodeRecord) -> Void
    let onCancel: () -> Void

    @State private var searchText = ""

    private var hasActiveRecords: Bool {
        records.contains { $0.isActive() }
    }

    var body: some View {
        NavigationStack {
            Group {
                if hasActiveRecords {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        content(at: context.date)
                    }
                } else {
                    content(at: .now)
                }
            }
            .background(AutoFillTheme.canvas.ignoresSafeArea())
            .navigationTitle("CodeDrop 验证码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", action: onCancel)
                        .foregroundStyle(AutoFillTheme.link)
                }
            }
        }
        .tint(AutoFillTheme.link)
    }

    @ViewBuilder
    private func content(at now: Date) -> some View {
        let ranked = AutoFillCodeStore.rankedRecords(
            for: requestHosts,
            in: filteredRecords,
            preferredRecordID: preferredRecordID,
            at: now
        )
        let active = ranked.filter { $0.isActive(at: now) }
        let expired = ranked.filter { !$0.isActive(at: now) }

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let primaryHost = requestHosts.first {
                    ContextHostBanner(host: primaryHost)
                }

                if !records.isEmpty {
                    SearchField(text: $searchText)
                }

                if records.isEmpty {
                    EmptyCodesCard(
                        icon: "drop.fill",
                        title: "暂无可填充的验证码",
                        detail: "通过快捷指令收到短信或通知验证码后，会自动同步到这里，轻点即可无剪贴板直填。"
                    )
                } else if ranked.isEmpty {
                    EmptyCodesCard(
                        icon: "magnifyingglass",
                        title: "没有匹配的验证码",
                        detail: "可以尝试清空搜索词，查看最近收到的全部验证码。"
                    )
                } else {
                    if !active.isEmpty {
                        sectionHeader(title: "有效验证码", count: active.count)
                        VStack(spacing: 10) {
                            ForEach(active) { record in
                                CodeRecordButton(
                                    record: record,
                                    isActive: true,
                                    isMatched: isMatched(record),
                                    now: now,
                                    action: { onSelect(record) }
                                )
                            }
                        }
                    }

                    if !expired.isEmpty {
                        sectionHeader(title: "最近记录", count: expired.count)
                        VStack(spacing: 10) {
                            ForEach(expired) { record in
                                CodeRecordButton(
                                    record: record,
                                    isActive: false,
                                    isMatched: isMatched(record),
                                    now: now,
                                    action: { onSelect(record) }
                                )
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
    }

    private var filteredRecords: [AutoFillCodeRecord] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return records }
        return records.filter { record in
            if record.value.lowercased().contains(query) { return true }
            if record.groupedValue.lowercased().contains(query) { return true }
            if record.providerLabel.lowercased().contains(query) { return true }
            if record.displayOrigin.lowercased().contains(query) { return true }
            if record.domains.contains(where: { $0.lowercased().contains(query) }) { return true }
            return false
        }
    }

    private func isMatched(_ record: AutoFillCodeRecord) -> Bool {
        if let preferredRecordID, record.id == preferredRecordID { return true }
        return record.matchScore(for: requestHosts) > 0
    }

    private func sectionHeader(title: LocalizedStringKey, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(AutoFillTheme.secondary)
            Text(verbatim: "\(count)")
                .font(.caption.weight(.medium))
                .foregroundStyle(AutoFillTheme.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }
}

private struct ContextHostBanner: View {
    let host: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "globe")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AutoFillTheme.link)
                .accessibilityHidden(true)

            Text("正在为 \(host) 查找验证码")
                .font(.subheadline)
                .foregroundStyle(AutoFillTheme.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(AutoFillTheme.soft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(AutoFillTheme.secondary)
                .accessibilityHidden(true)

            TextField("搜索来源、域名或数字", text: $text)
                .font(.body)
                .foregroundStyle(AutoFillTheme.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(AutoFillTheme.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, text.isEmpty ? 12 : 0)
        .frame(minHeight: 44)
        .background(AutoFillTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(AutoFillTheme.hairline, lineWidth: 0.75)
        }
    }
}

private struct CodeRecordButton: View {
    let record: AutoFillCodeRecord
    let isActive: Bool
    let isMatched: Bool
    let now: Date
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 6) {
                        headerInfo
                        statusBadge
                    }
                } else {
                    HStack(alignment: .top, spacing: 10) {
                        headerInfo
                        Spacer(minLength: 8)
                        statusBadge
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(record.groupedValue)
                        .font(.system(.title2, design: .monospaced).weight(.semibold))
                        .foregroundStyle(isActive ? AutoFillTheme.ink : AutoFillTheme.secondary)
                        .environment(\.layoutDirection, .leftToRight)
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("填入")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isActive ? AutoFillTheme.link : AutoFillTheme.secondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(AutoFillTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isMatched && isActive ? AutoFillTheme.link.opacity(0.45) : AutoFillTheme.hairline,
                        lineWidth: isMatched && isActive ? 1.25 : 0.75
                    )
            }
        }
        .buttonStyle(AutoFillPressButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(record.providerLabel)，验证码 \(record.value)，\(statusAccessibilityLabel)")
        .accessibilityHint("轻点以直接填入验证码，不使用剪贴板")
    }

    private var headerInfo: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(record.providerLabel)
                    .font(.headline)
                    .foregroundStyle(AutoFillTheme.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if isMatched {
                    Text("匹配")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AutoFillTheme.link)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(AutoFillTheme.soft, in: Capsule())
                }
            }

            HStack(spacing: 6) {
                Text(relativeTimeLabel)
                    .font(.caption)
                    .foregroundStyle(AutoFillTheme.secondary)

                if let domain = record.domains.first {
                    Text(verbatim: "·")
                        .font(.caption)
                        .foregroundStyle(AutoFillTheme.secondary)
                    Text(domain)
                        .font(.caption)
                        .foregroundStyle(AutoFillTheme.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: isActive ? "checkmark.circle.fill" : "clock")
                .font(.caption.weight(.semibold))
            Text(statusText)
                .font(.caption.weight(.medium))
                .monospacedDigit()
        }
        .foregroundStyle(isActive ? AutoFillTheme.successText : AutoFillTheme.secondary)
        .accessibilityHidden(true)
    }

    private var statusText: String {
        guard isActive else { return String(localized: "已过期") }
        let remaining = max(1, Int(ceil(record.expiresAt.timeIntervalSince(now))))
        if remaining >= 60 {
            let mins = remaining / 60
            let secs = remaining % 60
            return secs == 0 ? String(localized: "剩余 \(mins) 分钟") : String(localized: "剩余 \(mins) 分 \(secs) 秒")
        }
        return String(localized: "剩余 \(remaining) 秒")
    }

    private var statusAccessibilityLabel: String {
        isActive ? statusText : String(localized: "已过期，仍可轻点填入")
    }

    private var relativeTimeLabel: String {
        let elapsed = max(0, Int(now.timeIntervalSince(record.receivedAt)))
        if elapsed < 15 { return String(localized: "刚刚") }
        if elapsed < 60 { return String(localized: "\(elapsed) 秒前") }
        if elapsed < 3600 { return String(localized: "\(elapsed / 60) 分钟前") }
        return record.receivedAt.formatted(date: .omitted, time: .shortened)
    }
}

private struct EmptyCodesCard: View {
    let icon: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(AutoFillTheme.link)
                .frame(width: 56, height: 56)
                .background(AutoFillTheme.soft, in: Circle())
                .accessibilityHidden(true)

            Text(title)
                .font(.headline)
                .foregroundStyle(AutoFillTheme.ink)
                .multilineTextAlignment(.center)

            Text(detail)
                .font(.subheadline)
                .foregroundStyle(AutoFillTheme.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
        .background(AutoFillTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(AutoFillTheme.hairline, lineWidth: 0.75)
        }
    }
}

// MARK: - Extension Configuration View

private struct AutoFillConfigurationView: View {
    let storedCount: Int
    let activeCount: Int
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(spacing: 12) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundStyle(AutoFillTheme.link)
                            .frame(width: 64, height: 64)
                            .background(AutoFillTheme.soft, in: Circle())
                            .accessibilityHidden(true)

                        Text("CodeDrop 自动填充已开启")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(AutoFillTheme.ink)
                            .multilineTextAlignment(.center)

                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption.weight(.semibold))
                            Text(statusSummary)
                                .font(.footnote.weight(.semibold))
                        }
                        .foregroundStyle(AutoFillTheme.successText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .padding(.horizontal, 16)
                    .background(AutoFillTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(AutoFillTheme.hairline, lineWidth: 0.75)
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        FeatureRow(
                            icon: "key.viewfinder",
                            title: "无剪贴板直接填充",
                            detail: "在 Safari 和支持一次性验证码的 App 输入框中，直接从键盘上方或自动填充列表一键填入，不写入系统剪贴板。"
                        )
                        Divider()
                        FeatureRow(
                            icon: "checkmark.shield",
                            title: "可与系统密码同时使用",
                            detail: "CodeDrop 仅提供一次性验证码，不影响 Apple 密码、1Password 等密码管理器的密码与通行密钥填充。"
                        )
                        Divider()
                        FeatureRow(
                            icon: "lock.fill",
                            title: "仅限本机硬件加密存储",
                            detail: "验证码通过共享钥匙串仅保存在当前设备上，不上传任何服务器。"
                        )
                    }
                    .padding(18)
                    .background(AutoFillTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(AutoFillTheme.hairline, lineWidth: 0.75)
                    }

                    Button(action: onDone) {
                        Text("完成")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(AutoFillTheme.actionFill, in: Capsule())
                    }
                    .buttonStyle(AutoFillPressButtonStyle())
                    .padding(.top, 4)
                }
                .frame(maxWidth: 560)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .background(AutoFillTheme.canvas.ignoresSafeArea())
            .navigationTitle("CodeDrop 自动填充")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", action: onDone)
                        .fontWeight(.semibold)
                        .foregroundStyle(AutoFillTheme.link)
                }
            }
        }
        .tint(AutoFillTheme.link)
    }

    private var statusSummary: String {
        if activeCount > 0 {
            return String(localized: "已同步 \(activeCount) 条有效验证码")
        }
        if storedCount > 0 {
            return String(localized: "已就绪 · 最近有 \(storedCount) 条记录")
        }
        return String(localized: "已就绪 · 收到验证码后自动同步")
    }
}

private struct FeatureRow: View {
    let icon: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(AutoFillTheme.link)
                .frame(width: 28, height: 28)
                .background(AutoFillTheme.soft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AutoFillTheme.ink)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(AutoFillTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct AutoFillPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.14, extraBounce: 0), value: configuration.isPressed)
    }
}
