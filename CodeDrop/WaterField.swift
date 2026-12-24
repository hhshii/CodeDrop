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
