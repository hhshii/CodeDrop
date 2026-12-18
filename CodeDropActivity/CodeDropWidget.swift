import AppIntents
import SwiftUI
import WidgetKit

struct CodeDropCodesEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetCodeSnapshot
    var isPreview = false

    var recentCodes: [WidgetCodeItem] {
        snapshot.codes
    }
}

struct CodeDropCodesProvider: TimelineProvider {
    func placeholder(in context: Context) -> CodeDropCodesEntry {
        sampleEntry(at: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (CodeDropCodesEntry) -> Void) {
        let now = Date.now
        let live = WidgetCodeStore.load()
        if context.isPreview && live.codes.isEmpty {
            completion(sampleEntry(at: now))
        } else {
            completion(CodeDropCodesEntry(date: now, snapshot: live))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CodeDropCodesEntry>) -> Void) {
        let now = Date.now
        let snapshot = WidgetCodeStore.load()
        var dates = Set<Date>([now])
        if let copiedUntil = snapshot.copiedUntil, copiedUntil > now {
            dates.insert(copiedUntil)
        }
        let entries = dates.sorted().map { CodeDropCodesEntry(date: $0, snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .never))
    }

    private func sampleEntry(at now: Date) -> CodeDropCodesEntry {
        let sample = WidgetCodeSnapshot(
            codes: [
                WidgetCodeItem(
                    id: "sample-1",
                    value: "482916",
                    service: "Apple",
                    displayOrigin: "Apple",
                    receivedAt: now,
                    expiresAt: now.addingTimeInterval(180)
                ),
                WidgetCodeItem(
                    id: "sample-2",
                    value: "739104",
                    service: "GitHub",
                    displayOrigin: "GitHub",
                    receivedAt: now.addingTimeInterval(-35),
                    expiresAt: now.addingTimeInterval(145)
                ),
            ],
            latestShortcutService: "Apple",
            latestShortcutDate: now
        )
        return CodeDropCodesEntry(date: now, snapshot: sample, isPreview: true)
    }
}

struct CodeDropCodesWidget: Widget {
    static let kind = "CodeDropCodesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: CodeDropCodesProvider()) { entry in
            CodeDropWidgetView(entry: entry)
        }
        .configurationDisplayName("验证码")
        .description("在桌面查看当前有效验证码，点按即可直接复制。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct CodeDropWidgetView: View {
    let entry: CodeDropCodesEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let recent = entry.recentCodes
        Group {
            switch family {
            case .systemSmall:
                smallView(recent.first)
            default:
                mediumView(recent)
            }
        }
        .containerBackground(for: .widget) {
            widgetBackground
        }
        .widgetURL(URL(string: "codedrop://open"))
    }

    private var widgetBackground: some View {
        let dark = scheme == .dark
        return ZStack {
            dark ? Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
                 : Color.white
            if !dark {
                LinearGradient(
                    colors: [Color(red: 230 / 255, green: 241 / 255, blue: 255 / 255).opacity(0.45), .clear],
                    startPoint: .topTrailing,
                    endPoint: .bottomLeading
                )
            }
        }
    }

    private var primaryInk: Color {
        scheme == .dark
            ? Color(red: 245 / 255, green: 245 / 255, blue: 247 / 255)
            : Color(red: 17 / 255, green: 17 / 255, blue: 19 / 255)
    }

    private var secondaryInk: Color {
        scheme == .dark
            ? Color(red: 158 / 255, green: 158 / 255, blue: 166 / 255)
            : Color(red: 90 / 255, green: 90 / 255, blue: 96 / 255)
    }

    private var rowSurface: Color {
        scheme == .dark
            ? Color.white.opacity(0.08)
            : Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
    }

    private var successTint: Color {
        scheme == .dark
            ? Color(red: 66 / 255, green: 217 / 255, blue: 123 / 255)
            : Color(red: 21 / 255, green: 110 / 255, blue: 59 / 255)
    }

    // MARK: - Small Widget

    @ViewBuilder
    private func smallView(_ code: WidgetCodeItem?) -> some View {
        if let code {
            let copied = entry.snapshot.isCopied(code.id, at: entry.date)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 6) {
                    CodeActivityMark(size: 20)
                    Spacer(minLength: 6)
                    Text(code.formattedTime)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(secondaryInk)
                        .lineLimit(1)
                        .fixedSize()
                }
                .layoutPriority(2)

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 2) {
                    Text(code.providerLabel)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(primaryInk)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                        .privacySensitive()

                    Text(verbatim: code.groupedValue)
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .foregroundStyle(primaryInk)
                        .environment(\.layoutDirection, .leftToRight)
                        .privacySensitive()
                        .widgetAccentable()
                        .layoutPriority(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)

                Spacer(minLength: 6)

                widgetCopyButton(codeID: code.id, copied: copied, style: .fullWidth)
                    .layoutPriority(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                CodeActivityMark(size: 30)
                Spacer(minLength: 4)
                Text("等待验证码")
                    .font(.headline)
                    .foregroundStyle(primaryInk)
                if let service = entry.snapshot.latestShortcutService {
                    Text("最近：\(service)")
                        .font(.caption)
                        .foregroundStyle(secondaryInk)
                        .lineLimit(1)
                        .privacySensitive()
                } else {
                    Text("收到短信后自动显示")
                        .font(.caption)
                        .foregroundStyle(secondaryInk)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    // MARK: - Medium Widget

    @ViewBuilder
    private func mediumView(_ codes: [WidgetCodeItem]) -> some View {
        if codes.isEmpty {
            HStack(spacing: 14) {
                CodeActivityMark(size: 46)
                VStack(alignment: .leading, spacing: 4) {
                    Text("暂无有效验证码")
                        .font(.headline)
                        .foregroundStyle(primaryInk)
                    if let service = entry.snapshot.latestShortcutService,
                       let date = entry.snapshot.latestShortcutDate {
                        Text("最近自动收码：\(service) · \(date.formatted(date: .omitted, time: .shortened))")
                            .font(.subheadline)
                            .foregroundStyle(secondaryInk)
                            .lineLimit(2)
                            .privacySensitive()
                    } else {
                        Text("收到短信验证码后，会在这里实时显示并支持一键复制。")
                            .font(.caption)
                            .foregroundStyle(secondaryInk)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else if codes.count == 1, let code = codes.first {
            let copied = entry.snapshot.isCopied(code.id, at: entry.date)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 7) {
                    CodeActivityMark(size: 20)
                    if code.hasResolvedProvider {
                        Text("验证码")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(secondaryInk)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(rowSurface, in: Capsule())
                            .fixedSize()
                    }
                    Spacer(minLength: 6)
                    Text(code.formattedTime)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(secondaryInk)
                        .lineLimit(1)
                        .fixedSize()
                }
                .layoutPriority(2)

                Spacer(minLength: 6)

                VStack(alignment: .leading, spacing: 2) {
                    Text(code.providerLabel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(primaryInk)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .privacySensitive()

                    HStack(alignment: .center, spacing: 12) {
                        Text(verbatim: code.groupedValue)
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(primaryInk)
                            .environment(\.layoutDirection, .leftToRight)
                            .privacySensitive()
                            .widgetAccentable()

                        Spacer(minLength: 8)

                        widgetCopyButton(codeID: code.id, copied: copied, style: .standard)
                            .fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            let compactHeight = codes.count >= 3
            VStack(alignment: .leading, spacing: compactHeight ? 4 : 6) {
                HStack(spacing: 6) {
                    CodeActivityMark(size: compactHeight ? 15 : 16)
                    Text("最近验证码")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(secondaryInk)
                    Spacer(minLength: 0)
                    Text("\(codes.count) 条")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(secondaryInk)
                        .padding(.horizontal, 7)
                        .padding(.vertical, compactHeight ? 1 : 2)
                        .background(rowSurface, in: Capsule())
                }

                VStack(spacing: compactHeight ? 4 : 6) {
                    ForEach(codes.prefix(3)) { item in
                        mediumRow(item, compactHeight: compactHeight)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func mediumRow(_ item: WidgetCodeItem, compactHeight: Bool) -> some View {
        let copied = entry.snapshot.isCopied(item.id, at: entry.date)
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: compactHeight ? 0 : 1) {
                Text(item.providerLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(primaryInk)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .privacySensitive()
                Text(item.formattedTime)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(secondaryInk)
                    .lineLimit(1)
            }
            .frame(minWidth: 64, maxWidth: .infinity, alignment: .leading)

            Text(verbatim: item.groupedValue)
                .font(.system(compactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .layoutPriority(1)
                .foregroundStyle(primaryInk)
                .environment(\.layoutDirection, .leftToRight)
                .privacySensitive()
                .widgetAccentable()

            widgetCopyButton(codeID: item.id, copied: copied, style: .compact)
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, compactHeight ? 4 : 6)
        .frame(maxHeight: .infinity)
        .background(rowSurface, in: .rect(cornerRadius: compactHeight ? 10 : 12, style: .continuous))
    }

    private enum CopyButtonStyle {
        case fullWidth
        case standard
        case compact

        var horizontalPadding: CGFloat {
            switch self {
            case .fullWidth: 12
            case .standard: 14
            case .compact: 9
            }
        }

        var verticalPadding: CGFloat {
            switch self {
            case .fullWidth: 7
            case .standard: 8
            case .compact: 5
            }
        }

        var iconFont: Font {
            switch self {
            case .fullWidth: .caption.weight(.semibold)
            case .standard: .caption.weight(.semibold)
            case .compact: .caption2.weight(.semibold)
            }
        }

        var labelFont: Font {
            switch self {
            case .fullWidth: .footnote.weight(.semibold)
            case .standard: .subheadline.weight(.semibold)
            case .compact: .caption.weight(.semibold)
            }
        }
    }

    @ViewBuilder
    private func widgetCopyButton(codeID: String, copied: Bool, style: CopyButtonStyle) -> some View {
        let expands = style == .fullWidth
        if copied {
            HStack(spacing: 4) {
                Image(systemName: "checkmark")
                    .font(style.iconFont)
                Text("已复制")
                    .font(style.labelFont)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(successTint)
            .padding(.horizontal, style.horizontalPadding)
            .padding(.vertical, style.verticalPadding)
            .frame(maxWidth: expands ? .infinity : nil)
            .background(successTint.opacity(0.14), in: Capsule())
        } else if #available(iOS 27.0, *) {
            Button(intent: RequestActivityCopyIntent(codeID: codeID)) {
                copyButtonLabel(style: style, expands: expands)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("复制验证码")
        } else {
            Link(destination: URL(string: "codedrop://copy/\(codeID)")!) {
                copyButtonLabel(style: style, expands: expands)
            }
            .accessibilityLabel("复制验证码")
        }
    }

    private func copyButtonLabel(style: CopyButtonStyle, expands: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "document.on.document")
                .font(style.iconFont)
            Text("复制")
                .font(style.labelFont)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, style.horizontalPadding)
        .padding(.vertical, style.verticalPadding)
        .frame(maxWidth: expands ? .infinity : nil)
        .background(CodeActivityStyle.copyButtonTint, in: Capsule())
    }
}
