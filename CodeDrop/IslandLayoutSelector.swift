import SwiftUI

struct IslandLayoutSelector: View {
    @Binding var selection: CodeIslandLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var highlight

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            choice(.large, title: "大字", detail: "分组放大更易读", sample: "482 916")
            choice(.inline, title: "并排", detail: "紧凑完整显示", sample: "482916")
        }
        .padding(5)
        .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: DesignTokens.Layout.cardRadius, style: .continuous))
        .animation(reduceMotion ? nil : DesignTokens.Motion.spatial, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("灵动岛布局")
    }

    private func choice(
        _ value: CodeIslandLayout,
        title: LocalizedStringKey,
        detail: LocalizedStringKey,
        sample: String
    ) -> some View {
        let selected = selection == value
        return Button {
            selection = value
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.body)
                        .foregroundStyle(selected ? DesignTokens.Colors.brandAccent : DesignTokens.Colors.secondaryText.opacity(0.65))
                        .accessibilityHidden(true)
                }
                Text(verbatim: sample)
                    .font(.system(value == .large ? .title3 : .callout, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(selected ? DesignTokens.Colors.ink : DesignTokens.Colors.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .environment(\.layoutDirection, .leftToRight)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(selected ? DesignTokens.Colors.brandAccent : DesignTokens.Colors.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: DesignTokens.Layout.cardRadius - 5, style: .continuous)
                        .fill(DesignTokens.Colors.accentSoft)
                        .matchedGeometryEffect(id: "style", in: highlight)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackStyle())
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(detail))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
