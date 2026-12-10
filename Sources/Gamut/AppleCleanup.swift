import Foundation
import GamutCore

#if canImport(FoundationModels)
    import FoundationModels
#endif

/// Tidies text with the model that ships with macOS (Apple Intelligence), in this process.
enum AppleCleanup {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
            if #available(macOS 26.0, *), case .available = SystemLanguageModel.default.availability
            {
                return true
            }
        #endif
        return false
    }

    /// Nil when the model is unavailable, refuses the text or its answer is not trusted.
    static func clean(_ raw: String, rewrite: Bool = false, vocabulary: [String] = []) async
        -> String?
    {
        #if canImport(FoundationModels)
            guard #available(macOS 26.0, *), isAvailable else { return nil }
            let session = LanguageModelSession(
                instructions: Dictation.prompt(rewrite: rewrite, vocabulary: vocabulary))
            let answer = try? await session.respond(
                to: "<transcript>\(raw)</transcript>", options: GenerationOptions(temperature: 0)
            ).content
            return answer.flatMap { Dictation.cleaned($0, raw: raw) }
        #else
            return nil
        #endif
    }
}
