import AppIntents

struct ReceiveCodeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "识别验证码短信"
    static let description = IntentDescription("从快捷指令传入的短信中识别验证码，并在设备上提醒。")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "短信正文")
    var message: String

    static var parameterSummary: some ParameterSummary {
        Summary("识别来自 \(\.$message) 的验证码")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        let codeToCopy: String?
        do {
            codeToCopy = try await CodeInbox.shared.receiveForAutomation(message)
        } catch CodeDropError.unrecognizedCode {
            // A message can match a trigger word without containing a usable code.
            codeToCopy = nil
        }
        return .result(value: codeToCopy)
    }
}
