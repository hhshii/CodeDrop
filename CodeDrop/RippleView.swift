import SwiftUI

/// Clean Apple-native neutral grouped canvas with a subtle top cool ambient wash in Light Mode
/// and true OLED black in Dark Mode — zero purple blobs, keeping content and Liquid Glass crisp.
struct WaterField: View {
    var focused = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .top) {
            DesignTokens.Colors.groupedBackground
            if scheme == .light {
                LinearGradient(
                    colors: [
                        DesignTokens.Colors.sky.opacity(focused ? 0.055 : 0.035),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .center
                )
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct RippleView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    var body: some View {
        let arrived = settled || reduceMotion
        let dark = scheme == .dark
        GeometryReader { proxy in
            let unit = min(proxy.size.width / 356, proxy.size.height / 266)
            ZStack {
                Ellipse()
                    .fill(RadialGradient(colors: [DesignTokens.Colors.sky.opacity(0.32), .clear],
                                         center: .center, startRadius: 0, endRadius: 140 * unit))
                    .frame(width: 288 * unit, height: 74 * unit)
                    .offset(y: 61 * unit)
                ForEach(0..<4) { index in
                    let diameter = CGFloat(106 + index * 88) * unit
                    let intensity = 1 - Double(index) * 0.22
                    Ellipse()
                        .fill(.linearGradient(colors: [.white.opacity(dark ? 0.04 : 0.28),
                                                         DesignTokens.Colors.sky.opacity(0.06), .clear],
                                               startPoint: .top, endPoint: .bottom))
                        .overlay {
                            Ellipse().stroke(.linearGradient(stops: [
                                .init(color: .white.opacity(dark ? 0.16 : 0.90), location: 0.1),
                                .init(color: DesignTokens.Colors.sky.opacity(0.24), location: 0.48),
                                .init(color: .white.opacity(dark ? 0.36 : 0.92), location: 0.80),
                                .init(color: DesignTokens.Colors.ice.opacity(0.26), location: 1)
                            ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                        }
                        .frame(width: diameter, height: diameter * 0.31)
                        .opacity(arrived ? intensity : 0)
                        .scaleEffect(arrived ? 1 : 0.63)
                        .offset(y: 57 * unit)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.48).delay(Double(index) * 0.055),
                                   value: arrived)
                }
                Ellipse()
                    .fill(RadialGradient(
                        colors: [DesignTokens.Colors.action.opacity(0.20), .clear],
                        center: .center, startRadius: 0, endRadius: 42 * unit
                    ))
                    .frame(width: 86 * unit, height: 20 * unit)
                    .offset(y: 53 * unit)
                CodeActivityMark(size: 144 * unit)
                    .shadow(color: DesignTokens.Colors.action.opacity(dark ? 0.12 : 0.18), radius: 12 * unit, y: 8 * unit)
                    .scaleEffect(arrived ? 1 : 0.90)
                    .offset(y: (arrived ? -31 : -55) * unit)
                    .animation(reduceMotion ? nil : .spring(duration: 0.56, bounce: 0.22), value: arrived)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onAppear { settled = true }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
