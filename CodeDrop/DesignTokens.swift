import SwiftUI

enum DesignTokens {
    enum Colors {
        static let brandAccent = Color("AccentColor")
        static let action = CodeActivityStyle.copyButtonTint
        static let ink = adaptive(0x111113, 0xF5F5F7)
        static let secondaryText = adaptive(0x5A5A60, 0x9E9EA6)
        static let groupedBackground = adaptive(0xF2F2F7, 0x000000)
        static let elevatedSurface = adaptive(0xFFFFFF, 0x1C1C1E)
        static let accentSoft = adaptive(0xE6F1FF, 0x132B4A)
        static let successText = adaptive(0x156E3B, 0x42D97B)
        static let success = Color(red: 24 / 255, green: 122 / 255, blue: 66 / 255)
        static let warningText = adaptive(0x9A4D00, 0xFFB340)
        static let error = adaptive(0xC92A2A, 0xFF6961)
        static let hairline = ink.opacity(0.08)
        static let sky = adaptive(0x3AA0FF, 0x47A3FF)
        static let ice = adaptive(0x70D6FF, 0x5AC8FA)
        static let tileSurface = adaptive(0xF3F4F8, 0x26262A)
        static let tileUpperTint = adaptive(0xFFFFFF, 0x2F2F35)
        static let tileBorder = adaptive(0xE2E5EC, 0x38383E)

        private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
            Color(uiColor: UIColor { traits in
                let value = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(red: CGFloat(value >> 16) / 255,
                               green: CGFloat(value >> 8 & 255) / 255,
                               blue: CGFloat(value & 255) / 255, alpha: 1)
            })
        }
    }

    enum Layout {
        static let column: CGFloat = 560
        static let inset: CGFloat = 20
        /// Minimum height of a settings row.
        static let actionHeight: CGFloat = 52
        /// Minimum height of a full-width primary button.
        static let primaryHeight: CGFloat = 54
        static let touchTarget: CGFloat = 44
        /// Shared corner radius for grouped cards on every screen.
        static let cardRadius: CGFloat = 22
    }

    enum Motion {
        static let press = Animation.snappy(duration: 0.12, extraBounce: 0)
        static let feedback = Animation.smooth(duration: 0.20)
        static let spatial = Animation.spring(duration: 0.36, bounce: 0.08)
        static let confirmSweep = Animation.timingCurve(0.23, 1.0, 0.32, 1.0, duration: 0.24)
    }
}

/// The one card treatment used by Home, Settings, onboarding and the guide, so
/// fill, corner radius and hairline cannot drift apart between screens.
private struct CardSurface: ViewModifier {
    let radius: CGFloat
    let stroke: Color?
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let hairline = colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.04)
        content
            .background(DesignTokens.Colors.elevatedSurface, in: shape)
            .overlay {
                shape
                    .strokeBorder(stroke ?? hairline, lineWidth: stroke == nil ? 0.75 : 1)
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    func cardSurface(radius: CGFloat = DesignTokens.Layout.cardRadius, stroke: Color? = nil) -> some View {
        modifier(CardSurface(radius: radius, stroke: stroke))
    }

    /// Keeps a compact control visually small while meeting the 44 pt touch target.
    func minimumTouchTarget() -> some View {
        frame(minWidth: DesignTokens.Layout.touchTarget, minHeight: DesignTokens.Layout.touchTarget)
            .contentShape(Rectangle())
    }
}

struct FlowBackground: View {
    var body: some View {
        DesignTokens.Colors.groupedBackground
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
