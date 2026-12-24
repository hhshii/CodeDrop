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
    @State private var autoCopyHaptic = 0

    var body: some View {
        TabView(selection: $selection) {
            Tab("验证码", systemImage: "drop.fill", value: Section.codes) {
                NavigationStack { HomeView(inbox: inbox, isSelected: selection == .codes) }
            }
            Tab("设置", systemImage: "gearshape", value: Section.settings) {
                NavigationStack { SetupView(inbox: inbox) }
            }
            .badge(inbox.shouldShowSettingsUpdateBadge ? 1 : 0)
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .fullScreenCover(isPresented: $showingOnboarding) {
            OnboardingFlow(inbox: inbox) {
                hasCompletedOnboarding = true
                showingOnboarding = false
            }
        }
        .onOpenURL { url in
            guard url.scheme == "codedrop" else { return }
            if url.host == "open" {
                selection = .codes
                return
            }
            guard url.host == "copy" else { return }
            let codeID = url.lastPathComponent
            guard !codeID.isEmpty, codeID != "/" else { return }
            selection = .codes
            // An unstructured task on purpose: `.task(id:)` would be cancelled as soon as its
            // id is consumed, which skips the wait for the scene to become active and makes
            // the clipboard write fail on a cold launch.
            Task {
                do {
                    try await inbox.completeForegroundCopy(id: codeID)
                    autoCopyHaptic += 1
                } catch {
                    // Code may already be copied or deleted; HomeView shows current state.
                }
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
