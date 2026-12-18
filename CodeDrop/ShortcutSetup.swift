import SwiftUI

enum ShortcutTriggerMode: String, CaseIterable, Identifiable {
    case notification
    case message

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .notification: "通知触发"
        case .message: "短信关键词"
        }
    }
}

enum ShortcutLanguagePack: String, CaseIterable, Identifiable {
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en
    case ja
    case ko
    case fr
    case de
    case es
    case it
    case pt
    case ru
    case ar

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .zhHans: "简体中文"
        case .zhHant: "繁體中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "Français"
        case .de: "Deutsch"
        case .es: "Español"
        case .it: "Italiano"
        case .pt: "Português"
        case .ru: "Русский"
        case .ar: "العربية"
        }
    }

    var keywords: [String] {
        switch self {
        case .zhHans: ["验证码", "校验码", "动态码", "认证码", "动态口令", "安全码", "确认码", "OTP", "code"]
        case .zhHant: ["驗證碼", "認證碼", "校驗碼", "動態碼", "確認碼", "安全碼", "動態口令", "OTP", "code"]
        case .en: ["code", "OTP", "one-time", "to verify", "to sign in", "2FA", "passcode"]
        case .ja: ["認証", "コード", "確認番号", "ワンタイム", "OTP", "code"]
        case .ko: ["인증", "보안 코드", "확인번호", "일회용", "OTP", "code"]
        case .fr: ["code", "vérification", "sécurité", "OTP", "usage unique"]
        case .de: ["Code", "Bestätigungscode", "Sicherheitscode", "Einmalcode", "OTP"]
        case .es: ["código", "verificación", "seguridad", "OTP", "code"]
        case .it: ["codice", "verifica", "sicurezza", "OTP", "code"]
        case .pt: ["código", "verificação", "segurança", "OTP", "code"]
        case .ru: ["код", "подтверждения", "безопасности", "OTP", "code"]
        case .ar: ["رمز", "كود", "التحقق", "OTP", "code"]
        }
    }

    var resourceName: String { "CodeDropMessages-\(rawValue)" }

    var templateURL: URL? {
        guard #available(iOS 27.0, *) else { return nil }
        return ShortcutCatalog.url(for: resourceName, title: ShortcutCatalog.receiveName)
    }

    static var systemDefault: Self {
        for identifier in Locale.preferredLanguages {
            let normalized = identifier.lowercased()
            if normalized.hasPrefix("zh-hant") || normalized.hasPrefix("zh-tw")
                || normalized.hasPrefix("zh-hk") || normalized.hasPrefix("zh-mo") {
                return .zhHant
            }
            if normalized.hasPrefix("zh") { return .zhHans }
            if normalized.hasPrefix("ja") { return .ja }
            if normalized.hasPrefix("ko") { return .ko }
            if normalized.hasPrefix("fr") { return .fr }
            if normalized.hasPrefix("de") { return .de }
            if normalized.hasPrefix("es") { return .es }
            if normalized.hasPrefix("it") { return .it }
            if normalized.hasPrefix("pt") { return .pt }
            if normalized.hasPrefix("ru") { return .ru }
            if normalized.hasPrefix("ar") { return .ar }
            if normalized.hasPrefix("en") { return .en }
        }
        return .en
    }
}

enum ShortcutCatalog {
    private static let language = Bundle.main.preferredLocalizations.first ?? "zh-Hans"
    private static let names: [String] = {
        if let url = Bundle.main.url(forResource: "Titles", withExtension: "json", subdirectory: "ShortcutTemplates"),
           let data = try? Data(contentsOf: url),
           let titles = try? JSONDecoder().decode([String: [String]].self, from: data),
           let localized = titles[language], localized.count == 3 {
            return localized
        }
        return ["验证码自动识别", "验证码复制", "验证码到期收起"]
    }()

    static var receiveName: String { names[0] }
    static var copyName: String { names[1] }
    static var copyTemplate: URL? { url(for: "CodeDropBackgroundCopy", title: copyName) }
    static var expiryTemplate: URL? { url(for: "CodeDropExpiry", title: names[2]) }

    fileprivate static func url(for resource: String, title: String) -> URL? {
        guard let file = Bundle.main.resourceURL?
            .appending(path: "ShortcutTemplates/\(language)/\(resource)")
            .appending(component: "\(title).shortcut"),
              FileManager.default.fileExists(atPath: file.path) else { return nil }
        return file
    }

    static var notificationTemplate: URL? {
        guard #available(iOS 27.0, *) else { return nil }
        return url(for: "CodeDropNotification", title: receiveName)
    }

    static func template(for mode: ShortcutTriggerMode, language: ShortcutLanguagePack) -> URL? {
        switch mode {
        case .notification: notificationTemplate
        case .message: language.templateURL
        }
    }

    static var hasAnyTemplate: Bool {
        notificationTemplate != nil || ShortcutLanguagePack.systemDefault.templateURL != nil
    }
}

/// Interactive selector supporting both Notification Trigger (recommended, 1 rule, all languages)
/// and per-language Message Trigger (compact keyword set matched to current system language).
struct ShortcutAutomationContent: View {
    @Binding var mode: ShortcutTriggerMode
    @Binding var language: ShortcutLanguagePack
    var showsActionButton: Bool = true
    var onTemplateShared: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("触发方式", selection: $mode) {
                ForEach(ShortcutTriggerMode.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .sensoryFeedback(.selection, trigger: mode)

            Group {
                switch mode {
                case .notification:
                    notificationCard
                case .message:
                    messageCard
                }
            }
            .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: mode)

            if showsActionButton {
                actionButton
            }
        }
    }

    private var notificationCard: some View {
        NumberedThreeStepsCard(
            step1Title: "点击添加",
            step1Detail: "轻点下方按钮打开分享菜单",
            step2Title: "选择快捷指令并保存",
            step2Detail: "选择「快捷指令」并确认添加",
            step3Title: "在自动化中打开开关",
            step3Detail: "在快捷指令「资料库 → 自动化」中打开开关"
        )
    }

    private var messageCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text("短信关键词语言")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Menu {
                    ForEach(ShortcutLanguagePack.allCases) { pack in
                        Button {
                            language = pack
                        } label: {
                            if pack == language {
                                Label(pack.displayName, systemImage: "checkmark")
                            } else {
                                Text(pack.displayName)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(language.displayName)
                            .font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(DesignTokens.Colors.accentSoft, in: Capsule())
                }
                .sensoryFeedback(.selection, trigger: language)
                .accessibilityLabel("选择短信关键词语言")
            }

            NumberedThreeStepsCard(
                step1Title: "点击添加",
                step1Detail: "轻点下方按钮添加「\(language.displayName)」模板",
                step2Title: "选择快捷指令并保存",
                step2Detail: "选择「快捷指令」并确认添加",
                step3Title: "在自动化中打开开关",
                step3Detail: "在快捷指令「资料库 → 自动化」中打开开关"
            )
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        if let template = ShortcutCatalog.template(for: mode, language: language) {
            ShareLink(item: template) {
                Label(
                    mode == .notification
                        ? "添加全能自动收码模板"
                        : "添加\(language.displayName)短信模板",
                    systemImage: "plus"
                )
                .font(.headline)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(DesignTokens.Colors.action)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .simultaneousGesture(TapGesture().onEnded { onTemplateShared?() })
            .accessibilityHint("打开分享菜单，随后需要在快捷指令中完成添加与启用")
        } else {
            OpenShortcutsButton()
        }
    }
}

/// Standalone setup block used inside Settings.
struct ShortcutSetup: View {
    @State private var mode: ShortcutTriggerMode = .notification
    @State private var language: ShortcutLanguagePack = .systemDefault

    var body: some View {
        ShortcutAutomationContent(mode: $mode, language: $language)
    }
}

struct ManualShortcutSetup: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                ShortcutStep(icon: "bell.badge", title: "方式一：通知触发（推荐，全语言）",
                             detail: "在「快捷指令 → 自动化」新建「通知」自动化，选择「信息」或其他 App（不限关键词），将通知内容传入「识别验证码短信」。")
                Divider().overlay(DesignTokens.Colors.hairline)
                ShortcutStep(icon: "message", title: "方式二：收到信息关键词",
                             detail: "新建「信息」自动化，设为包含当前语言的关键词（如「验证码」），将「短信正文」绑定到「自动化输入」的内容。")
                Divider().overlay(DesignTokens.Colors.hairline)
                ShortcutStep(icon: "bolt.fill", title: "立即运行",
                             detail: "保存并启用。若希望在锁屏时自动接收，请在快捷指令隐私设置中允许锁定时运行。")
            }
            .padding(16)
            .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(DesignTokens.Colors.hairline, lineWidth: 1)
            }

            OpenShortcutsButton()
        }
    }
}

struct OpenShortcutsButton: View {
    var body: some View {
        Link(destination: URL(string: "shortcuts://")!) {
            Label("打开快捷指令", systemImage: "arrow.up.forward.app")
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .tint(DesignTokens.Colors.action)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }
}

private struct KeywordChipGrid: View {
    let keywords: [String]
    private let columns = [GridItem(.adaptive(minimum: 74), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            ForEach(keywords, id: \.self) { word in
                Text(word)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DesignTokens.Colors.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(DesignTokens.Colors.accentSoft.opacity(0.75), in: Capsule())
            }
        }
    }
}

private struct ShortcutStep: View {
    let icon: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DesignTokens.Colors.brandAccent)
                .frame(width: 36, height: 36)
                .background(DesignTokens.Colors.accentSoft, in: .rect(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
