import SwiftUI

struct HistoryView: View {
    let inbox: CodeInbox
    @Environment(\.calendar) private var calendar
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmsClear = false
    @State private var clearFailed = false

    var body: some View {
        Group {
            if inbox.historyUnavailable {
                ContentUnavailableView {
                    Label("无法读取历史", systemImage: "lock")
                } description: {
                    Text("请解锁 iPhone 后重试。")
                } actions: {
                    Button("重试") { Task { await inbox.restore() } }
                }
            } else if !inbox.historyLoaded {
                ProgressView("正在读取历史")
            } else if inbox.history.isEmpty {
                EmptyHistory()
            } else {
                let days = HistoryDay.group(inbox.history, calendar: calendar)
                HistoryList(inbox: inbox, days: days)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { FlowBackground() }
        .navigationTitle("全部历史")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if !inbox.history.isEmpty || inbox.historyUnavailable {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("清空所有验证码", systemImage: "trash") { confirmsClear = true }
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .confirmationDialog("清空所有验证码？", isPresented: $confirmsClear, titleVisibility: .visible) {
                            Button("清空全部记录", role: .destructive, action: clear)
                            Button("取消", role: .cancel) {}
                        } message: {
                            Text("这会删除本机的所有记录，包括当前验证码。此操作无法撤销。")
                        }
                }
            }
        }
        .alert("未能清空记录", isPresented: $clearFailed) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请稍后重试。")
        }
        .sensoryFeedback(.error, trigger: clearFailed) { _, failed in failed }
        .accessibilityHidden(scenePhase != .active)
    }

    private func clear() {
        Task {
            do { try await inbox.clearHistory() }
            catch { clearFailed = true }
        }
    }
}

private struct HistoryList: View {
    let inbox: CodeInbox
    let days: [HistoryDay]

    @Environment(\.scenePhase) private var scenePhase
    @State private var searchText = ""

    var body: some View {
        let sections = HistoryDay.filtered(days, searchText: searchText)
        List {
            if sections.isEmpty {
                noMatches
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            ForEach(sections) { section in
                Section {
                    ForEach(section.entries) { entry in
                        CodeHistoryRow(inbox: inbox, entry: entry)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(DesignTokens.Colors.elevatedSurface)
                    }
                } header: {
                    HistoryDayTitle(day: section.id, count: section.entries.count)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .frame(maxWidth: DesignTokens.Layout.column)
        .frame(maxWidth: .infinity)
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "搜索来源或验证码")
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { searchText = "" }
        }
    }

    private var noMatches: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.largeTitle)
                .foregroundStyle(DesignTokens.Colors.secondaryText)
                .accessibilityHidden(true)
            Text("没有匹配的验证码")
                .font(.headline)
                .foregroundStyle(DesignTokens.Colors.ink)
            Button("清除搜索") {
                searchText = ""
            }
            .frame(minHeight: DesignTokens.Layout.touchTarget)
            .buttonStyle(PressFeedbackStyle())
            .foregroundStyle(DesignTokens.Colors.brandAccent)
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 48)
        .frame(maxWidth: .infinity)
    }
}

private struct EmptyHistory: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 46, weight: .medium))
                .foregroundStyle(DesignTokens.Colors.brandAccent)
                .padding(.bottom, 12)
                .accessibilityHidden(true)
            Text("暂无记录")
                .font(.title2.bold())
                .foregroundStyle(DesignTokens.Colors.ink)
            Text("识别过的验证码会按日期显示在这里。")
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Colors.secondaryText)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 330)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }
}

private struct HistoryDay: Identifiable {
    let id: Date
    var entries: [CapturedCode]

    static func group(_ history: [CapturedCode], calendar: Calendar) -> [Self] {
        // CodeInbox keeps receivedAt in descending order, including late arrivals.
        var days: [Self] = []
        for entry in history {
            if let start = days.last?.id, entry.receivedAt >= start {
                days[days.count - 1].entries.append(entry)
            } else {
                days.append(Self(id: calendar.startOfDay(for: entry.receivedAt), entries: [entry]))
            }
        }
        return days
    }

    static func filtered(_ days: [Self], searchText: String) -> [Self] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return days }
        let digits = query.filter { !$0.isWhitespace }
        let numeric = digits.utf8.allSatisfy { (48...57).contains($0) }
        let hasLetters = digits.contains(where: \.isLetter)

        var origins: [String: Bool] = [:]
        func matches(_ origin: String) -> Bool {
            if let result = origins[origin] { return result }
            let result = origin.localizedStandardContains(query)
            origins[origin] = result
            return result
        }

        return days.compactMap { day in
            let entries = day.entries.filter { entry in
                if matches(entry.displayOrigin) { return true }
                // Keep localized comparison for other scripts and older non-normalized values.
                if entry.value.utf8.allSatisfy({ (48...57).contains($0) }) {
                    if numeric { return entry.value.contains(digits) }
                    if hasLetters { return false }
                }
                return entry.value.localizedStandardContains(digits)
            }
            return entries.isEmpty ? nil : Self(id: day.id, entries: entries)
        }
    }
}

private struct HistoryDayTitle: View {
    let day: Date
    let count: Int
    @Environment(\.calendar) private var calendar

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if calendar.isDateInToday(day) {
                    Text("今天")
                } else if calendar.isDateInYesterday(day) {
                    Text("昨天")
                } else {
                    Text(day, format: .dateTime.year().month().day())
                }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(DesignTokens.Colors.secondaryText)
            Spacer(minLength: 4)
            Text("\(count) 条")
                .font(.caption.monospacedDigit())
                .foregroundStyle(DesignTokens.Colors.secondaryText)
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct CodeHistoryRow: View {
    let inbox: CodeInbox
    let entry: CapturedCode

    @Environment(\.scenePhase) private var scenePhase
    @State private var copyFeedback = 0
    @State private var failure: LocalizedStringResource?
    @State private var showFailure = false

    var body: some View {
        let isVisible = scenePhase == .active
        let content = HistoryEntryLabel(
            entry: entry,
            isVisible: isVisible,
            isCopied: isVisible && inbox.copyReceipt?.codeID == entry.id
        )
        Group {
            if isVisible {
                Button(action: copy) { content }
                    .buttonStyle(PressFeedbackStyle())
                    .accessibilityHint("轻点复制验证码")
            } else {
                content
            }
        }
        .contextMenu {
            if isVisible {
                Button("复制验证码", systemImage: "document.on.document", action: copy)
            }
            Button("删除记录", systemImage: "trash", role: .destructive, action: delete)
        }
        .swipeActions(edge: .leading) {
            if isVisible {
                Button("复制", systemImage: "document.on.document", action: copy)
                    .tint(DesignTokens.Colors.action)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("删除", systemImage: "trash", role: .destructive, action: delete)
        }
        .sensoryFeedback(.success, trigger: copyFeedback)
        .sensoryFeedback(.error, trigger: showFailure) { _, failed in failed }
        .alert("操作未完成", isPresented: $showFailure, presenting: failure) { _ in
            Button("好", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }

    private func copy() {
        Task {
            do {
                try await inbox.copySaved(entry)
                guard inbox.copyReceipt?.codeID == entry.id else { return }
                copyFeedback += 1
                AccessibilityNotification.Announcement("验证码已复制").post()
            } catch {
                failure = (error as? CodeDropError)?.localizedStringResource ?? "请稍后再试。"
                showFailure = true
            }
        }
    }

    private func delete() {
        Task {
            do {
                try await inbox.deleteHistory(id: entry.id)
            } catch {
                failure = "删除失败，请稍后重试。"
                showFailure = true
            }
        }
    }
}

private struct HistoryEntryLabel: View {
    let entry: CapturedCode
    let isVisible: Bool
    let isCopied: Bool

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 9))
            : AnyLayout(HStackLayout(spacing: 10))
        HStack(alignment: stacked ? .top : .center, spacing: 14) {
            if isVisible && !typeSize.isAccessibilitySize {
                ServiceGlyph(entry: entry, size: 42)
                    .accessibilityHidden(true)
            }
            layout {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: isVisible ? entry.groupedDisplayValue : "••• •••")
                        .font(.system(.title2, weight: .semibold))
                        .monospacedDigit()
                        .environment(\.layoutDirection, .leftToRight)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(DesignTokens.Colors.ink)
                        .privacySensitive()
                        .speechSpellsOutCharacters()
                    let metadata = stacked
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
                    metadata {
                        Text(isVisible ? entry.displayOrigin : "••••")
                            .lineLimit(stacked ? nil : 2)
                            .privacySensitive()
                        if !stacked { Text(verbatim: "·").accessibilityHidden(true) }
                        Text(entry.receivedAt, style: .time).monospacedDigit().fixedSize()
                    }
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                status
            }
        }
        .padding(.horizontal, DesignTokens.Layout.inset)
        .padding(.vertical, 15)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var status: some View {
        HStack(spacing: 5) {
            Image(systemName: isCopied ? "checkmark.circle.fill" : "document.on.document")
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .accessibilityHidden(true)
            Text(isCopied ? "已复制" : "复制")
                .contentTransition(reduceMotion ? .identity : .opacity)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(isCopied ? DesignTokens.Colors.successText : DesignTokens.Colors.brandAccent)
        .fixedSize(horizontal: true, vertical: false)
        .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: isCopied)
    }
}
