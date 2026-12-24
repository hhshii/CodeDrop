import SwiftUI
import UIKit

struct ManualEntry: View {
    let inbox: CodeInbox
    let composer: CodeComposer
    let selectedID: String?
    let finish: (_ duplicate: CapturedCode?, _ copied: Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var editing: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    inputPreview
                    InputDock(composer: composer, focus: $editing, paste: readPaste, submit: { submit(copy: $0) })
                }
                .padding(.vertical, 24)
                .frame(maxWidth: DesignTokens.Layout.column)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background { FlowBackground() }
            .navigationTitle("手动识别")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", role: .cancel) { dismiss() }
                        .disabled(composer.isBusy)
                }
            }
        }
        .interactiveDismissDisabled(composer.isBusy)
        .onAppear { editing = composer.candidate == nil }
        .sensoryFeedback(.error, trigger: composer.issue != nil) { _, value in value }
    }

    @ViewBuilder private var inputPreview: some View {
        VStack(spacing: 12) {
            if let result = composer.candidate {
                Text(result.service ?? String(localized: "识别结果"))
                    .font(.headline)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .multilineTextAlignment(.center)
                    .privacySensitive()
                PrivateDigits(value: result.value, size: 64)
                    .contentTransition(reduceMotion ? .identity : .numericText())
            } else if composer.isBusy {
                ProgressView("正在识别").tint(DesignTokens.Colors.brandAccent)
            } else {
                Image(systemName: "text.viewfinder").font(.system(size: 36, weight: .light))
                    .foregroundStyle(DesignTokens.Colors.brandAccent).accessibilityHidden(true)
                Text("输入短信或 4 至 8 位数字")
                    .font(.body).multilineTextAlignment(.center)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
            }
        }
        .padding(.horizontal, 20)
        .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: composer.candidate != nil)
    }

    private func readPaste(_ provider: NSItemProvider?) {
        composer.read(provider) { value in
            let recent = Array(inbox.history.lazy.filter(\.isActive).prefix(3))
            if let match = composer.duplicate(value, in: recent, selectedID: selectedID) {
                finish(match, false)
            } else {
                submit(copy: false, pasted: value)
            }
        }
    }

    private func submit(copy: Bool, pasted: String? = nil) {
        guard !composer.isBusy else { return }
        editing = false
        Task {
            if await composer.submit(to: inbox, copy: copy, pasted: pasted) {
                finish(nil, copy)
            } else if let issue = composer.issue {
                editing = true
                AccessibilityNotification.Announcement(String(localized: issue)).post()
            }
        }
    }
}

private struct InputDock: View {
    @Bindable var composer: CodeComposer
    let focus: FocusState<Bool>.Binding
    let paste: @MainActor (NSItemProvider?) -> Void
    let submit: (Bool) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let drafting = focus.wrappedValue || composer.hasDraft
        let stacked = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: 12) {
            let layout = stacked ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                HStack(spacing: 11) {
                    if !drafting && !stacked {
                        Image(systemName: "pencil.line")
                            .font(.title3)
                            .foregroundStyle(DesignTokens.Colors.brandAccent)
                            .accessibilityHidden(true)
                    }
                    TextField("短信正文", text: $composer.text,
                              prompt: Text("输入短信或验证码").foregroundStyle(DesignTokens.Colors.secondaryText),
                              axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...4)
                        .font(.body)
                        .focused(focus)
                        .disabled(composer.isBusy)
                        .privacySensitive()
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .accessibilityLabel("短信正文")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .padding(.leading, 12)
                .contentShape(Rectangle())
                .onTapGesture { if !composer.isBusy { focus.wrappedValue = true } }
                if composer.isBusy {
                    ProgressView().tint(DesignTokens.Colors.action)
                        .frame(width: 64, height: 48)
                        .accessibilityLabel(composer.operation == .copy ? "正在复制" : "正在识别")
                } else if composer.hasDraft {
                    Button("清除", systemImage: "xmark.circle.fill") {
                        composer.reset()
                        focus.wrappedValue = true
                    }
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .frame(minWidth: 44, minHeight: 44)
                } else {
                    SystemPasteControl(load: paste)
                        .id(scheme)
                        .frame(minWidth: 90, maxWidth: stacked ? .infinity : 106, minHeight: 50)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .allowsHitTesting(!composer.isBusy)
            .padding(8)
            .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 33))
            .overlay {
                RoundedRectangle(cornerRadius: 33, style: .continuous)
                    .strokeBorder(DesignTokens.Colors.brandAccent.opacity(focus.wrappedValue ? 0.72 : 0.12),
                                  lineWidth: focus.wrappedValue ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: DesignTokens.Colors.action.opacity(0.07), radius: 14, y: 6)
            if let issue = composer.issue {
                Label { Text(issue) } icon: { Image(systemName: "exclamationmark.circle") }
                    .foregroundStyle(DesignTokens.Colors.error)
                    .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
            }
            if drafting && !composer.trimmed.isEmpty {
                GlassEffectContainer(spacing: 10) {
                    layout {
                        if composer.candidate != nil && composer.savedID == nil {
                            Button("只识别") { submit(false) }
                                .buttonStyle(.glass)
                                .buttonBorderShape(.capsule)
                                .controlSize(.large)
                                .accessibilityHint("保存到历史，不写入剪贴板")
                        }
                        Button {
                            submit(composer.candidate != nil || composer.savedID != nil)
                        } label: {
                            Text(actionTitle)
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(DesignTokens.Colors.action)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                    }
                }
                .disabled(composer.isBusy)
            }
        }
        .padding(.horizontal, DesignTokens.Layout.inset)
    }

    private var actionTitle: LocalizedStringKey {
        switch composer.operation {
        case .copy: "正在复制…"
        case .recognize: "正在识别…"
        case .paste: "粘贴中…"
        case nil:
            if composer.savedID != nil { "重试复制" }
            else if composer.candidate != nil { "复制验证码" }
            else { "提取验证码" }
        }
    }
}

/// The system performs the clipboard access only in response to a tap.
private struct SystemPasteControl: UIViewRepresentable {
    let load: @MainActor (NSItemProvider?) -> Void

    func makeCoordinator() -> Target { Target(self) }

    func makeUIView(context: Context) -> UIPasteControl {
        let config = UIPasteControl.Configuration()
        config.displayMode = .iconAndLabel
        config.cornerStyle = .capsule
        // UIPasteControl snapshots its configuration. Resolve before creating it
        // so switching appearances does not leave the previous foreground behind.
        let traits = UITraitCollection(userInterfaceStyle: context.environment.colorScheme == .dark ? .dark : .light)
        config.baseForegroundColor = .white
        config.baseBackgroundColor = UIColor(DesignTokens.Colors.action)
            .resolvedColor(with: traits)
        let control = UIPasteControl(configuration: config)
        control.target = context.coordinator
        control.accessibilityHint = String(localized: "从短信中提取验证码，不会自动改写剪贴板")
        return control
    }

    func updateUIView(_ control: UIPasteControl, context: Context) {
        context.coordinator.owner = self
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIPasteControl, context: Context) -> CGSize? {
        let intrinsic = uiView.intrinsicContentSize
        return CGSize(width: proposal.width ?? intrinsic.width, height: max(50, intrinsic.height))
    }

    @MainActor
    final class Target: UIResponder {
        var owner: SystemPasteControl

        init(_ owner: SystemPasteControl) {
            self.owner = owner
            super.init()
            pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
        }

        override func canPaste(_ itemProviders: [NSItemProvider]) -> Bool {
            itemProviders.count == 1 && itemProviders[0].canLoadObject(ofClass: NSString.self)
        }

        override func paste(itemProviders: [NSItemProvider]) {
            owner.load(itemProviders.count == 1 ? itemProviders.first : nil)
        }
    }
}
