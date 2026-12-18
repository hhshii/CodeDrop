import Foundation

@MainActor
enum OTPContextRanker {
    private static let clauseBreak = /[。！？；，、;!?\r\n]/
    private static let authentication = /(?i)登录|登入|登錄|验证|驗證|认证|認證|核验|账号恢复|密码重置|安全口令|sign[ -]?in|log[ -]?in|verif(?:y|ication)|authenticate|one[ -]?time|confirm(?:ation)?|2fa|two[ -]?factor|認証|確認|ログイン|ワンタイム|인증|로그인|본인확인|v[ée]rif|connexion|authentification|best[äa]tig|anmeld|sicherheit|verificaci[óo]n|verifica[çc][ãa]o|seguridad|seguran[çc]a|sicurezza|inlog|подтвержд|безопасност|вход|do[ğg]rulama|g[üu]venlik|weryfikac|verifikasi|pengesahan|x[áa]c minh|ยืนยัน|التحقق|الأمان/
    private static let input = /(?i)输入|輸入|填写|填入|键入|鍵入|\benter\b|\btype\b|\buse\b|入力|입력|saisissez|utilisez|entrez|eingeben|verwenden|ingresa|introduce|usa|digite|inserisci|введите|используйте|girin|wpisz|masukkan|nh[ậa]p|กรอก|أدخل/
    private static let expiry = /(?i)有效|失效|分钟内|分鐘內|expire|valid|minutes?|mins?|分間|분|valable|g[üu]ltig|v[áa]lido|valido|действител|dakika|minut|menit|ph[úu]t|นาที|دقائق/

    static func evaluate(in text: String) -> OTPScoreDecision {
        OTPCandidateScorer.evaluate(in: text)
    }

    static func code(in text: String) -> String? {
        OTPCandidateScorer.code(in: text)
    }

    static func code(in text: String, tag: (String) -> Set<NSRange>) -> String? {
        let ranges = OTPParser.eligibleRanges(in: text)
        guard !ranges.isEmpty else { return nil }
        let tags = tag(text)
        var scores: [String: Int] = [:]

        for (index, range) in ranges.enumerated() where tags.contains(NSRange(range, in: text)) {
            let start = index > 0 ? ranges[index - 1].upperBound : text.startIndex
            let end = index + 1 < ranges.count ? ranges[index + 1].lowerBound : text.endIndex
            let left = String(text[start..<range.lowerBound].suffix(40))
                .split(separator: clauseBreak, omittingEmptySubsequences: false).last ?? ""
            let right = String(text[range.upperBound..<end].prefix(40))
                .split(separator: clauseBreak, omittingEmptySubsequences: false).first ?? ""

            let context = String(left) + " " + right
            guard context.firstMatch(of: authentication) != nil else { continue }

            var score = 6
            if context.firstMatch(of: input) != nil { score += 2 }
            if context.firstMatch(of: expiry) != nil { score += 1 }
            let code = OTPText.compactCode(String(text[range]))
            scores[code] = max(score, scores[code] ?? 0)
        }

        let ranked = scores.sorted { $0.value > $1.value }
        guard let best = ranked.first, best.value >= 8 else { return nil }
        if ranked.count > 1, best.value - ranked[1].value < 2 { return nil }
        return best.key
    }
}
