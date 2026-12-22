import AppIntents

struct ReceiveCodeIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "识别验证码短信"
    static let description = IntentDescription("从快捷指令传入的短信中识别验证码，并在设备上提醒。")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "短信正文")
    var message: String

    @Parameter(title: "模板版本")
    var templateVersion: Int?

    @Parameter(title: "模板类型")
    var templateKind: String?

    static var parameterSummary: some ParameterSummary {
        Summary("识别来自 \(\.$message) 的验证码") {
            \.$templateVersion
            \.$templateKind
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        let codeToCopy: String?
        do {
            codeToCopy = try await CodeInbox.shared.receiveForAutomation(
                message,
                templateVersion: templateVersion,
                templateKind: templateKind
            )
        } catch CodeDropError.unrecognizedCode {
            // A message can match a trigger word without containing a usable code.
            codeToCopy = nil
        }
        return .result(value: codeToCopy)
    }
}
