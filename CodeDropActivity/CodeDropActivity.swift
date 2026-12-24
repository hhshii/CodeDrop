import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct CodeDropWidgetBundle: WidgetBundle {
    var body: some Widget {
        CodeDropActivity()
        CodeDropCodesWidget()
    }
}

struct CodeDropActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CodeActivityAttributes.self) { context in
            CodeLockScreenBannerContent(
                service: context.state.service,
                expiresAt: context.state.expiresAt,
                isStale: context.isStale,
                isCopied: context.state.copied == true,
                showsCopyButton: Self.canCopyInPlace(context.state)
            ) {
                if #available(iOS 27.0, *), context.state.backgroundCopyEnabled == true {
                    CopyButton(codeID: context.attributes.codeID)
                }
            }
            .widgetURL(URL(string: "codedrop://copy/\(context.attributes.codeID)"))
        } dynamicIsland: { context in
            let layout = context.state.layout ?? .inline
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    CodeActivityMark(size: 23)
                        .accessibilityLabel("CodeDrop 验证码")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if !context.isStale && context.state.copied != true {
                        Text("验证码")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(CodeActivityStyle.islandAccent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(CodeActivityStyle.islandSurface, in: Capsule())
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    CodeIslandExpandedBottomContent(
                        service: context.state.service,
                        displayCode: context.state.displayCode,
                        layout: layout,
                        isStale: context.isStale,
                        isCopied: context.state.copied == true
                    ) {
                        if #available(iOS 27.0, *), context.state.backgroundCopyEnabled == true {
                            CopyButton(codeID: context.attributes.codeID, iconOnly: layout == .large)
                        }
                    }
                }
            } compactLeading: {
                CodeActivityMark(size: 18)
                    .accessibilityLabel("CodeDrop 验证码")
            } compactTrailing: {
                CodeIslandCompactTrailingContent(
                    displayCode: context.state.displayCode,
                    isStale: context.isStale,
                    isCopied: context.state.copied == true
                )
            } minimal: {
                if context.isStale || context.state.copied == true {
                    CodeIslandCompactTrailingContent(displayCode: nil, isStale: context.isStale,
                                                     isCopied: context.state.copied == true)
                } else {
                    CodeActivityMark(size: 18)
                        .accessibilityLabel("CodeDrop 验证码")
                }
            }
            .keylineTint(CodeActivityStyle.islandAccent.opacity(0.65))
            .widgetURL(URL(string: "codedrop://copy/\(context.attributes.codeID)"))
        }
    }

    private static func canCopyInPlace(_ state: CodeActivityAttributes.ContentState) -> Bool {
        if #available(iOS 27.0, *) { return state.backgroundCopyEnabled == true }
        return false
    }
}

@available(iOS 27.0, *)
private struct CopyButton: View {
    let codeID: String
    var iconOnly = false

    var body: some View {
        Button(intent: RequestActivityCopyIntent(codeID: codeID)) {
            CodeActivityCopyLabel(iconOnly: iconOnly)
        }
        .accessibilityLabel("复制验证码")
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(CodeActivityStyle.copyButtonTint)
    }
}
