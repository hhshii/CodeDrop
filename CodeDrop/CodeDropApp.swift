import SwiftUI

@main
struct CodeDropApp: App {
    @Environment(\.scenePhase) private var phase
    private let inbox = CodeInbox.shared

    var body: some Scene {
        WindowGroup {
            AppTabs(inbox: inbox)
                .tint(DesignTokens.Colors.brandAccent)
                .task(id: phase) {
                    guard phase == .active else { return }
                    await inbox.restore()
                }
        }
    }
}

private struct AppTabs: View {
    enum Section { case codes, settings }

    let inbox: CodeInbox
    @State private var selection = Section.codes
    @AppStorage(OnboardingFlow.completedKey) private var hasCompletedOnboarding = false
    @State private var showingOnboarding = false
    @State private var pendingCopyID: String?
    @State private var autoCopyHaptic = 0
    @Environment(\.scenePhase) private var phase

    var body: some View {
        TabView(selection: $selection) {
            Tab("验证码", systemImage: "drop.fill", value: Section.codes) {
                NavigationStack { HomeView(inbox: inbox, isSelected: selection == .codes) }
            }
            Tab("设置", systemImage: "gearshape", value: Section.settings) {
                NavigationStack { SetupView(inbox: inbox) }
            }
        }
        .accessibilityHidden(phase != .active)
        .overlay {
            if phase != .active {
                FlowBackground().overlay { CodeActivityMark(size: 54) }
                    .accessibilityHidden(true)
            }
        }
        .fullScreenCover(isPresented: $showingOnboarding) {
            OnboardingFlow(inbox: inbox) {
                hasCompletedOnboarding = true
                showingOnboarding = false
            }
            .accessibilityHidden(phase != .active)
            .overlay {
                if phase != .active {
                    FlowBackground().overlay { CodeActivityMark(size: 54) }
                        .accessibilityHidden(true)
                }
            }
        }
        .onOpenURL { url in
            guard url.scheme == "codedrop", url.host == "copy" else { return }
            let codeID = url.lastPathComponent
            guard !codeID.isEmpty, codeID != "/" else { return }
            selection = .codes
            pendingCopyID = codeID
        }
        .task(id: pendingCopyID) {
            guard let id = pendingCopyID else { return }
            pendingCopyID = nil
            do {
                try await inbox.completeForegroundCopy(id: id)
                autoCopyHaptic += 1
            } catch {
                // Code may already be copied or expired; HomeView shows current state.
            }
        }
        .sensoryFeedback(.success, trigger: autoCopyHaptic)
        .onChange(of: inbox.historyLoaded, initial: true) { _, loaded in
            guard loaded, !hasCompletedOnboarding else { return }
            if !inbox.history.isEmpty {
                hasCompletedOnboarding = true
            } else {
                showingOnboarding = true
            }
        }
    }
}
