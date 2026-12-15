import SwiftUI
#if CODEDROP_WIDGET
import WidgetKit
#endif

enum CodeActivityStyle {
    static let copyButtonTint = Color(red: 0 / 255, green: 102 / 255, blue: 214 / 255)
    static let islandAccent = Color(red: 100 / 255, green: 181 / 255, blue: 255 / 255)
    static let onIsland = Color(red: 245 / 255, green: 245 / 255, blue: 247 / 255)
    static let islandSurface = Color.white.opacity(0.10)
    static let islandSuccess = Color(red: 66 / 255, green: 217 / 255, blue: 123 / 255)
}

struct CodeActivityMark: View {
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    private func tone(_ light: UInt32, _ dark: UInt32) -> Color {
        let value = scheme == .dark ? dark : light
        return Color(red: Double(value >> 16) / 255,
                     green: Double(value >> 8 & 255) / 255,
                     blue: Double(value & 255) / 255)
    }

    var body: some View {
        let backW = size * 0.80
        let backH = size * 0.54
        let frontW = size * 0.86
        let frontH = size * 0.58
        let corner = size * 0.16

        ZStack {
            // Back tilted mint-cyan card (mirrors AppIcon.icon BackCard)
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(.linearGradient(
                    colors: [tone(0x38E6DD, 0x36DED8), tone(0x20B0FD, 0x1EA2F7)],
                    startPoint: .top, endPoint: .bottom))
                .frame(width: backW, height: backH)
                .rotationEffect(.degrees(-10))
                .offset(x: -size * 0.03, y: -size * 0.11)

            // Front Apple system blue translucent card (mirrors AppIcon.icon FrontCard)
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(.linearGradient(
                    colors: [tone(0x2691FF, 0x349CFF).opacity(0.92), tone(0x005EE9, 0x0863ED).opacity(0.96)],
                    startPoint: .top, endPoint: .bottom))
                .overlay {
                    if size >= 24 {
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(.linearGradient(
                                colors: [.white.opacity(scheme == .dark ? 0.36 : 0.58), .white.opacity(0.08)],
                                startPoint: .top, endPoint: .bottom), lineWidth: max(0.6, size * 0.02))
                    }
                }
                .frame(width: frontW, height: frontH)
                .offset(x: size * 0.01, y: size * 0.08)

            // Crisp OTP dots (3 bold dots at tiny Dynamic Island size, 3+3 grouped dots at larger sizes)
            Group {
                if size < 26 {
                    HStack(spacing: size * 0.085) {
                        ForEach(0..<3, id: \.self) { _ in
                            Circle()
                                .fill(.white)
                                .frame(width: size * 0.145, height: size * 0.145)
                        }
                    }
                } else {
                    HStack(spacing: size * 0.10) {
                        HStack(spacing: size * 0.045) {
                            ForEach(0..<3, id: \.self) { _ in
                                Circle()
                                    .fill(.white)
                                    .frame(width: size * 0.082, height: size * 0.082)
                            }
                        }
                        HStack(spacing: size * 0.045) {
                            ForEach(0..<3, id: \.self) { _ in
                                Circle()
                                    .fill(.white)
                                    .frame(width: size * 0.082, height: size * 0.082)
                            }
                        }
                    }
                }
            }
            .offset(x: size * 0.01, y: size * 0.08)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
    }
}

struct CodeActivityCopyReceipt: View {
    var onDarkSurface = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = onDarkSurface || scheme == .dark
        Image(systemName: "checkmark.circle.fill")
            .font(.title2.weight(.semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(dark ? CodeActivityStyle.islandSuccess : Color(red: 21 / 255, green: 110 / 255, blue: 59 / 255))
            .frame(width: 36, height: 36)
            .accessibilityHidden(true)
    }
}

struct CodeActivityCopyLabel: View {
    var iconOnly = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "document.on.document")
                .font(.subheadline.weight(.semibold))
            if !iconOnly {
                Text("复制")
                    .font(.subheadline.weight(.semibold))
            }
        }
        .lineLimit(1)
        .foregroundStyle(.white)
        .padding(.horizontal, iconOnly ? 2 : 4)
        .frame(minWidth: iconOnly ? 28 : nil, minHeight: 34)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("复制验证码")
    }
}

struct CodeActivityCountdown: View {
    let expiresAt: Date
    var staticText: String? = nil

    var body: some View {
        Group {
            if let staticText {
                Text(verbatim: staticText)
            } else {
                let now = Date.now
                Text(timerInterval: now...max(now, expiresAt), countsDown: true)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.72)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityLabel("剩余可复制时间")
    }
}

/// The Lock Screen deliberately takes no code value, including for accessibility.
struct CodeLockScreenBannerContent<ActionView: View>: View {
    let service: String?
    let expiresAt: Date
    let isStale: Bool
    let isCopied: Bool
    var staticCountdown: String? = nil
    @ViewBuilder let trailingAction: () -> ActionView

    var body: some View {
        HStack(spacing: 14) {
            if isStale {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.secondary.opacity(0.14))
                    Image(systemName: "clock.badge.xmark")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 42, height: 42)
                .accessibilityHidden(true)
            } else {
                CodeActivityMark(size: 40)
                    .frame(width: 42, height: 42)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(service ?? "CodeDrop")
                        .font(.headline)
                        .lineLimit(1)
                        .privacySensitive()
                        .applyWidgetAccentable()
                    if !isStale && !isCopied {
                        Text("验证码")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.secondary.opacity(0.14), in: Capsule())
                    }
                }
                if isStale {
                    Text("验证码已过期")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if isCopied {
                    Label("已复制到剪贴板", systemImage: "checkmark")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color(red: 21 / 255, green: 110 / 255, blue: 59 / 255))
                } else {
                    Text("轻点右侧一键复制")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.primary)
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !isStale {
                if isCopied {
                    CodeActivityCopyReceipt()
                } else {
                    trailingAction().layoutPriority(1)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

struct CodeIslandExpandedBottomContent<ActionView: View>: View {
    let service: String?
    let displayCode: String?
    let layout: CodeIslandLayout
    let isStale: Bool
    let isCopied: Bool
    @ViewBuilder let trailingAction: () -> ActionView

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: layout == .large ? 2 : 4) {
                Text(service ?? "CodeDrop")
                    .privacySensitive()
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(CodeActivityStyle.onIsland.opacity(0.76))
                    .lineLimit(1)
                    .applyWidgetAccentable()

                if isStale {
                    Text("验证码已过期")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                } else if isCopied {
                    Text("已复制验证码")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(CodeActivityStyle.islandSuccess)
                } else if let value = displayCode {
                    IslandDigits(value: layout.displayedCode(value),
                                 font: .system(layout == .large ? .largeTitle : .title2, design: .rounded, weight: .bold))
                } else {
                    Text("收到验证码")
                        .font(.headline)
                        .foregroundStyle(CodeActivityStyle.onIsland)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isStale {
                if isCopied {
                    CodeActivityCopyReceipt(onDarkSurface: true)
                } else {
                    trailingAction().layoutPriority(1)
                }
            }
        }
        .padding(.top, 4)
    }
}

struct CodeIslandCompactTrailingContent: View {
    let displayCode: String?
    let isStale: Bool
    let isCopied: Bool

    var body: some View {
        if isStale {
            Image(systemName: "clock.badge.xmark")
                .foregroundStyle(.secondary)
                .accessibilityLabel("验证码已过期")
        } else if isCopied {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(CodeActivityStyle.islandAccent)
                .accessibilityLabel("已复制验证码")
        } else if let value = displayCode {
            IslandDigits(value: value, font: .system(.subheadline, design: .rounded, weight: .bold))
        }
    }
}

struct IslandDigits: View {
    let value: String
    let font: Font

    var body: some View {
        Text(verbatim: value)
            .font(font)
            .foregroundStyle(CodeActivityStyle.onIsland)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .privacySensitive()
            .environment(\.layoutDirection, .leftToRight)
            .speechSpellsOutCharacters(true)
    }
}

private extension View {
    @ViewBuilder
    func applyWidgetAccentable() -> some View {
        #if CODEDROP_WIDGET
        self.widgetAccentable()
        #else
        self
        #endif
    }
}
