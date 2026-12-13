import CoreML
import CreateML
import Foundation
import NaturalLanguage

@main
struct TrainWordTagger {
    typealias TemplateGroups = [String: [String: [String]]]
    typealias TaggingExample = (tokens: [String], labels: [String])

    struct Example {
        let text: String
        let expected: String?
    }

    @MainActor
    static func main() throws {
        var arguments = Array(CommandLine.arguments.dropFirst())
        let evaluateOnly = arguments.first == "--evaluate"
        if evaluateOnly { arguments.removeFirst() }
        guard arguments.count == 2 else {
            print("Usage: train-word-tagger [--evaluate] templates.json model.mlmodel")
            exit(2)
        }
        let templates = try JSONDecoder().decode(TemplateGroups.self, from: Data(contentsOf: URL(filePath: arguments[0])))
        let output = URL(filePath: arguments[1])
        let train = examples(in: ["seed", "train", "refine", "formatTrain"], from: templates)
        let validation = examples(in: ["validation", "formatValidation"], from: templates)
        let holdout = examples(in: ["test", "audit", "challenge", "formatHoldout"], from: templates)

        if evaluateOnly {
            try evaluateModel(at: output, examples: train + validation + holdout, group: "All synthetic templates")
            return
        }
        let trainTags = train.compactMap(tags(for:))
        let validationTags = validation.compactMap(tags(for:))
        guard trainTags.contains(where: { $0.labels.contains("OTP") }), !validationTags.isEmpty else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let parameters = MLWordTagger.ModelParameters(validation: .tuples(validationTags), algorithm: .crf(revision: 1))
        let model = try MLWordTagger(trainingData: trainTags, parameters: parameters)
        try model.write(to: output, metadata: MLModelMetadata(
            author: "CodeDrop", shortDescription: "Tags one-time code spans in digit-masked SMS text.", version: "1.0"
        ))

        print("Train templates: \(train.count), token-aligned: \(trainTags.count); validation: \(validationTags.count).")
        try evaluateModel(at: output, examples: holdout, group: "Held-out templates")
    }

    @MainActor
    static func evaluateModel(at output: URL, examples: [Example], group: String) throws {
        let compiled = try MLModel.compileModel(at: output)
        let runtimeModel = try OTPEntityTagger.loadModel(at: compiled)
        let fallback: @MainActor (String) -> String? = { text in
            OTPContextRanker.code(in: text, tag: { OTPEntityTagger.tokenRanges(in: $0, model: runtimeModel) })
        }
        print("\(group): \(examples.count).")
        evaluate(examples, name: "Rules", infer: { _ in nil })
        evaluate(examples, name: "Rules + entity model + context", infer: fallback)
    }

    static func examples(in splits: [String], from templates: TemplateGroups) -> [Example] {
        let values = ["code": "047281", "code4": "0972", "code8": "01392741", "id": "956812",
                      "parcel": "125731", "first": "901723", "second": "321948", "amount": "2352",
                      "decimal": "583.16", "year": "2026", "phone": "13002591231"]
        return splits.flatMap { split in
            let groups = templates[split] ?? [:]
            return groups.keys.sorted().flatMap { groups[$0] ?? [] }
        }.map { template in
            let expectedKey = ["code", "code4", "code8"].first { template.contains("{\($0)}") }
            let filled = values.reduce(template) { text, field in
                text.replacingOccurrences(of: "{\(field.key)}", with: field.value)
            }
            return Example(text: OTPText.normalized(filled), expected: expectedKey.flatMap { values[$0] })
        }
    }

    static func tags(for example: Example) -> TaggingExample? {
        let targetRanges = Set(OTPText.candidates(in: example.text).compactMap { range in
            String(example.text[range]) == example.expected ? NSRange(range, in: example.text) : nil
        })
        let masked = OTPText.maskedDigits(in: example.text)
        let tagger = NLTagger(tagSchemes: [.tokenType])
        tagger.string = masked
        var tokens: [String] = []
        var labels: [String] = []
        tagger.enumerateTags(in: masked.startIndex..<masked.endIndex, unit: .word, scheme: .tokenType,
                             options: [.omitWhitespace]) { _, range in
            tokens.append(String(masked[range]))
            labels.append(targetRanges.contains(NSRange(range, in: masked)) ? "OTP" : "OTHER")
            return true
        }
        guard !tokens.isEmpty, example.expected == nil || labels.contains("OTP") else { return nil }
        return (tokens, labels)
    }

    @MainActor
    static func evaluate(_ examples: [Example], name: String, infer: @MainActor (String) -> String?) {
        var correct = 0
        var wrong = 0
        var expected = 0
        for example in examples {
            let actual = OTPParser.code(in: example.text, infer: infer)
            if example.expected != nil { expected += 1 }
            if let actual {
                if actual == example.expected { correct += 1 }
                else { wrong += 1 }
            }
        }
        print("\(name): \(correct)/\(expected) codes recovered, \(wrong) wrong picks.")
    }
}
