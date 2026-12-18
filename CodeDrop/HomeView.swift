import SwiftUI

struct HomeView: View {
    let inbox: CodeInbox
    let isSelected: Bool

    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var composer = CodeComposer()
    @State private var showingEditor = false
    @State private var showingSetup = false
    @State private var showingGuide = false
    @State private var deckExpanded = false
    @State private var walletPosition = ScrollPosition(edge: .top)
    @State private var duplicateNotice = false
    @State private var targeting = false
    @State private var copyFeedback = 0
    @State private var error: LocalizedStringResource?

    private var recentEntries: [CapturedCode] {
        Array(inbox.history.prefix(10))
    }

    var body: some View {
        let entries = recentEntries

        Group {
            if inbox.historyUnavailable {
                ContentUnavailableView {
                    Label("暂时无法读取", systemImage: "lock")
                } description: {
                    Text("请解锁 iPhone 后重试。")
                } actions: {
                    Button("重试") { Task { await inbox.restore() } }
                        .buttonStyle(.glassProminent)
                        .tint(DesignTokens.Colors.action)
                        .buttonBorderShape(.capsule)
                }
            } else if !inbox.historyLoaded {
                ProgressView("正在恢复验证码")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if inbox.history.isEmpty {
                emptyOnboardingHero
            } else {
                mainDeckContent(entries: entries)
            }
        }
        .foregroundStyle(DesignTokens.Colors.ink)
        .background { HomeAmbientBackground() }
        .navigationTitle("验证码")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Text("验证码")
                    .font(.title.bold())
                    .foregroundStyle(DesignTokens.Colors.ink)
                    .fixedSize()
                    .accessibilityAddTraits(.isHeader)
            }
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .principal) {
                EmptyView()
            }
            if #available(iOS 27.0, *) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("添加验证码", systemImage: "plus") {
                        showingEditor = true
                    }
                    .disabled(!inbox.historyLoaded || inbox.historyUnavailable)
                    .accessibilityHint("输入或粘贴短信")
                }
                ToolbarOverflowMenu {
                    if inbox.historyLoaded && !inbox.historyUnavailable, let latest = entries.first {
                        Button("复制最新验证码", systemImage: "doc.on.doc") {
                            copy(latest)
                        }
                        NavigationLink {
                            HistoryView(inbox: inbox)
                        } label: {
                            Label("全部历史", systemImage: "clock.arrow.circlepath")
                        }
                        Divider()
                    }
                    Button("配置自动收码", systemImage: "bolt") { showingSetup = true }
                    Button("快捷指令教程", systemImage: "book.pages") { showingGuide = true }
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("添加验证码", systemImage: "plus") {
                        showingEditor = true
                    }
                    .disabled(!inbox.historyLoaded || inbox.historyUnavailable)
                    .accessibilityHint("输入或粘贴短信")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if inbox.historyLoaded && !inbox.historyUnavailable, let latest = entries.first {
                            Button("复制最新验证码", systemImage: "doc.on.doc") {
                                copy(latest)
                            }
                            NavigationLink {
                                HistoryView(inbox: inbox)
                            } label: {
                                Label("全部历史", systemImage: "clock.arrow.circlepath")
                            }
                            Divider()
                        }
                        Button("配置自动收码", systemImage: "bolt") { showingSetup = true }
                        Button("快捷指令教程", systemImage: "book.pages") { showingGuide = true }
                    } label: {
                        Label("更多操作", systemImage: "ellipsis")
                    }
                }
            }
        }
        .navigationDestination(isPresented: $showingSetup) {
            ShortcutSettings(inbox: inbox)
        }
        .dropDestination(for: String.self, isEnabled: canReceiveDrop) { items, _ in
            targeting = false
            guard items.count == 1, let input = items.first else { return }
            composer.text = input
            showingEditor = true
        }
        .modifier(DropFeedback(targeting: $targeting))
        .overlay {
            if targeting {
                Label("松开以识别短信", systemImage: "text.viewfinder")
                    .font(.headline)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .glassEffect(.regular.tint(DesignTokens.Colors.action), in: .capsule)
                    .foregroundStyle(.white)
                    .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showingEditor, onDismiss: composer.reset) {
            ManualEntry(inbox: inbox, composer: composer, selectedID: nil) { duplicate, copied in
                duplicateNotice = duplicate != nil
                if copied { copyFeedback += 1 }
                showingEditor = false
                if scene == .active && isSelected {
                    let message: LocalizedStringResource = duplicate != nil ? "已是当前验证码" : copied ? "验证码已复制" : "已识别验证码"
                    AccessibilityNotification.Announcement(String(localized: message)).post()
                }
            }
        }
        .sheet(isPresented: $showingGuide) {
            ShortcutVisualGuideSheet(initialTopic: .autoReceive)
        }
        .onChange(of: recentEntries.map(\.id)) { previous, current in
            duplicateNotice = false
            if let latest = current.first, !previous.contains(latest) {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.34, extraBounce: 0)) {
                    deckExpanded = false
                    walletPosition.scrollTo(edge: .top)
                }
            }
            if current.count < 2 { deckExpanded = false }
        }
        .onChange(of: isSelected) {
            if !isSelected { duplicateNotice = false; targeting = false }
        }
        .task(id: duplicateNotice) {
            guard duplicateNotice else { return }
            do { try await Task.sleep(for: .seconds(1.8)) } catch { return }
            duplicateNotice = false
        }
        .sensoryFeedback(.success, trigger: copyFeedback)
        .sensoryFeedback(.selection, trigger: deckExpanded)
        .alert("操作未完成", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            if let error { Text(error) }
        }
    }

    // MARK: - Latest Code Card + Recent Codes + All History Entry

    private func mainDeckContent(entries: [CapturedCode]) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                ExpandableCodeDeck(
                    entries: entries,
                    copiedID: inbox.copyReceipt?.codeID,
                    isExpanded: deckExpanded,
                    toggleExpand: {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.34, extraBounce: 0)) {
                            deckExpanded.toggle()
                        }
                    },
                    copy: copy,
                    delete: delete
                )
                .padding(.top, 4)

                if duplicateNotice {
                    Label("已是当前验证码", systemImage: "info")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .padding(.horizontal, DesignTokens.Layout.inset)
                }

                NavigationLink {
                    HistoryView(inbox: inbox)
                } label: {
                    AllHistoryEntryRow(totalCount: inbox.history.count)
                }
                .buttonStyle(PressFeedbackStyle())
                .padding(.horizontal, DesignTokens.Layout.inset)

                HomePermissionAttention(inbox: inbox)
                    .padding(.horizontal, DesignTokens.Layout.inset)
            }
            .padding(.bottom, 24)
            .frame(maxWidth: DesignTokens.Layout.column)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollPosition($walletPosition)
        .scrollIndicators(.hidden)
        .modifier(HomeScrollEnhancements())
    }

    // MARK: - Empty First-Time Hero

    private var emptyOnboardingHero: some View {
        GeometryReader { viewport in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 10)
                    EmptyWelcomeHero(
                        height: viewport.size.height,
                        openSetup: { showingSetup = true },
                        openGuide: { showingGuide = true }
                    )
                    Spacer(minLength: 22)
                    HomePermissionAttention(inbox: inbox)
                        .padding(.horizontal, DesignTokens.Layout.inset)
                    Label("本机识别，不保存短信正文", systemImage: "lock")
                        .font(.footnote)
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .padding(.top, 14)
                        .padding(.horizontal, DesignTokens.Layout.inset)
                }
                .padding(.bottom, 22)
                .frame(minHeight: viewport.size.height)
                .frame(maxWidth: DesignTokens.Layout.column)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var canReceiveDrop: Bool {
        isSelected && !showingSetup && !showingEditor && inbox.historyLoaded && !inbox.historyUnavailable
    }

    private func copy(_ entry: CapturedCode) {
        Task {
            do {
                try await inbox.copySaved(entry)
                guard inbox.copyReceipt?.codeID == entry.id else { return }
                copyFeedback += 1
                AccessibilityNotification.Announcement("验证码已复制").post()
            } catch { report(error) }
        }
    }

    private func delete(_ entry: CapturedCode) {
        Task {
            do {
                try await inbox.deleteHistory(id: entry.id)
            } catch { report(error) }
        }
    }

    private func report(_ failure: Error) {
        error = (failure as? CodeDropError)?.localizedStringResource ?? "请稍后再试。"
    }
}

private struct AllHistoryEntryRow: View {
    let totalCount: Int

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(DesignTokens.Colors.secondaryText)
                .accessibilityHidden(true)

            Text("全部历史")
                .font(.body.weight(.medium))
                .foregroundStyle(DesignTokens.Colors.ink)

            Spacer(minLength: 6)

            Text("\(totalCount)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(DesignTokens.Colors.secondaryText)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DesignTokens.Colors.secondaryText.opacity(0.6))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("查看全部历史验证码")
    }
}

private struct EmptyWelcomeHero: View {
    let height: CGFloat
    let openSetup: () -> Void
    let openGuide: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            if !typeSize.isAccessibilitySize {
                WalletPreview()
                    .frame(height: min(226, max(150, height * 0.30)))
                    .padding(.bottom, 24)
            }
            VStack(spacing: 8) {
                Text("添加第一张验证码卡片").font(.title2.bold())
                Text("轻点右上角「+」粘贴短信，或配置快捷指令，自动识别收到的验证码。")
                    .font(.body)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .frame(maxWidth: 315)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 24)

            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 10) {
                    Button(action: openSetup) {
                        Label("配置自动收码", systemImage: "bolt.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(DesignTokens.Colors.action)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)

                    Button(action: openGuide) {
                        Label("查看图文教程", systemImage: "book.pages")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                }
            }
            .padding(.horizontal, DesignTokens.Layout.inset)
            .padding(.top, 22)
        }
    }
}

private struct HomePermissionAttention: View {
    let inbox: CodeInbox
    @Environment(\.colorScheme) private var colorScheme

    private var needsAttention: Bool {
        !inbox.liveActivitiesEnabled || (inbox.notificationStatus != nil && !inbox.notificationsAllowed)
    }

    var body: some View {
        if needsAttention {
            VStack(alignment: .leading, spacing: 8) {
                Text("提醒权限待完善")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .padding(.horizontal, 4)

                AutomationStatusRows(inbox: inbox)
                    .padding(.vertical, 2)
                    .padding(.horizontal, 16)
                    .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 20, style: .continuous))
                    .overlay {
                        if colorScheme == .dark {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
                        }
                    }
            }
        }
    }
}

private struct HomeAmbientBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack(alignment: .top) {
            DesignTokens.Colors.groupedBackground
            // Static top atmospheric wash so Liquid Glass toolbars and controls refract soft light at 120Hz.
            LinearGradient(
                colors: [
                    DesignTokens.Colors.sky.opacity(colorScheme == .dark ? 0.14 : 0.12),
                    DesignTokens.Colors.brandAccent.opacity(colorScheme == .dark ? 0.05 : 0.04),
                    .clear
                ],
                startPoint: .top,
                endPoint: .center
            )
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct HomeScrollEnhancements: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 27.0, *) {
            content.swipeActionsContainer()
        } else {
            content
        }
    }
}

private struct DropFeedback: ViewModifier {
    @Binding var targeting: Bool
    func body(content: Content) -> some View {
        if #available(iOS 27.0, *) {
            content.onDropSessionUpdated { session in
                targeting = session.phase == .entering || session.phase == .active
            }
        } else { content }
    }
}
