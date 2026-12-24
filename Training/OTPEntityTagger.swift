import CoreML
import Foundation
import NaturalLanguage

@MainActor
enum OTPEntityTagger {
    private static let scheme = NLTagScheme("CodeDropOTP")
    private static let bundledModel: NLModel? = {
        guard let url = Bundle.main.url(forResource: "OTPEntities", withExtension: "mlmodelc") else { return nil }
        return try? loadModel(at: url)
    }()

    static func loadModel(at url: URL) throws -> NLModel {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        return try NLModel(mlModel: MLModel(contentsOf: url, configuration: configuration))
    }

    static func tokenRanges(in text: String, model: NLModel? = bundledModel) -> Set<NSRange> {
        guard let model else { return [] }
        let masked = OTPText.maskedDigits(in: text)
        let tagger = NLTagger(tagSchemes: [scheme])
        tagger.string = masked
        tagger.setModels([model], forTagScheme: scheme)

        var tagged = Set<NSRange>()
        tagger.enumerateTags(in: masked.startIndex..<masked.endIndex, unit: .word, scheme: scheme,
                             options: [.omitWhitespace]) { tag, range in
            if tag?.rawValue == "OTP" { tagged.insert(NSRange(range, in: masked)) }
            return true
        }
        return tagged
    }
}
