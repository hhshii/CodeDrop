import SwiftUI

struct PressFeedbackStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : DesignTokens.Motion.press, value: configuration.isPressed)
    }
}

struct FlowButtonStyle: ButtonStyle {
    var tint: Color = DesignTokens.Colors.action
    var foreground: Color = .white
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(enabled ? foreground : DesignTokens.Colors.secondaryText)
            .padding(.horizontal, 21)
            .padding(.vertical, 8)
            .frame(minHeight: DesignTokens.Layout.actionHeight)
            .background {
                Capsule().fill(enabled ? tint : DesignTokens.Colors.ink.opacity(0.08))
                    .overlay { Capsule().fill(.black.opacity(configuration.isPressed ? 0.12 : 0)) }
            }
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : DesignTokens.Motion.press, value: configuration.isPressed)
    }
}

/// The mark is a visual cue only. Service names in a message are self-reported.
struct ServiceGlyph: View {
    let entry: CapturedCode
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let service = entry.service, let first = service.first {
                Text(String(first).uppercased())
                    .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
            } else {
                Image(systemName: entry.source == .manual ? "pencil.line" : "message.fill")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
            }
        }
        .frame(width: size, height: size)
        .background(DesignTokens.Colors.accentSoft, in: .rect(cornerRadius: size * 0.32, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct PrivateDigits: View {
    let value: String
    let size: CGFloat

    var body: some View {
        Text(verbatim: value)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .tracking(-size * 0.022)
            .lineLimit(1)
            .minimumScaleFactor(0.32)
            .foregroundStyle(DesignTokens.Colors.ink)
            .environment(\.layoutDirection, .leftToRight)
            .speechSpellsOutCharacters()
            .privacySensitive()
    }
}
