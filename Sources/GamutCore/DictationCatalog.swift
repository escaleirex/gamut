// Generated from OpenWhispr's model registry (MIT). Edit with care.
import Foundation

/// A local speech model Gamut can run: Parakeet on the Neural Engine, or Whisper.
public struct SpeechModel: Identifiable, Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case zip(URL, root: String)
        /// A Hugging Face repository; only the entries a model needs are fetched.
        case tree(repo: String)
    }

    public enum Engine: Equatable, Sendable {
        case parakeet(version: String, source: Source, entries: [String])
        case whisper(file: String, url: URL)
        /// macOS's own model for one language (a locale identifier such as `pt_PT`).
        case apple(locale: String)
    }

    public let id: String
    public let name: String
    public let detail: String
    public let size: String
    public let languages: String
    public let engine: Engine

    public var isWhisper: Bool {
        if case .whisper = engine { true } else { false }
    }

    public var appleLocale: String? {
        if case .apple(let locale) = engine { locale } else { nil }
    }

    private static let applePrefix = "apple-speech-"

    /// Apple's built-in model for `locale`, named in English after its language.
    public static func apple(_ locale: String) -> SpeechModel {
        let language =
            Locale(identifier: "en").localizedString(forIdentifier: locale) ?? locale
        return SpeechModel(
            id: applePrefix + locale, name: "Apple on-device",
            detail: "Built into macOS; it downloads each language once", size: "Built in",
            languages: language, engine: .apple(locale: locale))
    }

    public static let defaultID = "openwhispr-ribbon-1"
    public static func named(_ id: String) -> SpeechModel {
        if id.hasPrefix(applePrefix) { return apple(String(id.dropFirst(applePrefix.count))) }
        return all.first { $0.id == id } ?? all[0]
    }

    public static let all: [SpeechModel] = [
        SpeechModel(
            id: "openwhispr-ribbon-1", name: "Ribbon 1",
            detail: "OpenWhispr's fast model for dictation and spoken code", size: "509 MB",
            languages: "25 languages",
            engine: .parakeet(
                version: "v3",
                source: .zip(
                    URL(
                        string:
                            "https://huggingface.co/OpenWhispr/ribbon-1/resolve/ba14e13d579ab6c5966abcd178a82bf4487cad90/coreml/openwhispr-ribbon-1-coreml.zip"
                    )!, root: "openwhispr-ribbon-1-coreml"),
                entries: [
                    "Preprocessor.mlmodelc", "Encoder.mlmodelc", "Decoder.mlmodelc",
                    "JointDecisionv3.mlmodelc", "parakeet_vocab.json",
                ])),
        SpeechModel(
            id: "parakeet-tdt-0.6b-v3", name: "Parakeet TDT 0.6B",
            detail: "Fast, detects the language on its own", size: "510 MB",
            languages: "25 languages",
            engine: .parakeet(
                version: "v3", source: .tree(repo: "FluidInference/parakeet-tdt-0.6b-v3-coreml"),
                entries: [
                    "Preprocessor.mlmodelc", "Encoder.mlmodelc", "Decoder.mlmodelc",
                    "JointDecisionv3.mlmodelc", "parakeet_vocab.json",
                ])),
        SpeechModel(
            id: "parakeet-unified-en-0.6b", name: "Parakeet Unified EN 0.6B",
            detail: "Most accurate English model", size: "613 MB", languages: "English",
            engine: .parakeet(
                version: "unified",
                source: .tree(repo: "FluidInference/parakeet-unified-en-0.6b-coreml"),
                entries: [
                    "parakeet_unified_encoder_int8.mlmodelc", "parakeet_unified_decoder.mlmodelc",
                    "parakeet_unified_joint_decision_single_step.mlmodelc", "vocab.json",
                    "metadata.json", "config.json",
                ])),
        SpeechModel(
            id: "parakeet-tdt-110m-en", name: "Parakeet TDT 110M EN",
            detail: "Light English model for slow machines", size: "185 MB", languages: "English",
            engine: .parakeet(
                version: "tdt110m",
                source: .tree(repo: "FluidInference/parakeet-tdt-ctc-110m-coreml"),
                entries: [
                    "Preprocessor.mlmodelc", "Decoder.mlmodelc", "JointDecision.mlmodelc",
                    "parakeet_vocab.json",
                ])),
        SpeechModel(
            id: "whisper-tiny", name: "Whisper Tiny", detail: "Fastest, lower quality",
            size: "75 MB", languages: "99 languages",
            engine: .whisper(
                file: "ggml-tiny.bin",
                url: URL(
                    string:
                        "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny.bin")!)
        ),
        SpeechModel(
            id: "whisper-base", name: "Whisper Base", detail: "Good balance", size: "142 MB",
            languages: "99 languages",
            engine: .whisper(
                file: "ggml-base.bin",
                url: URL(
                    string:
                        "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin")!)
        ),
        SpeechModel(
            id: "whisper-small", name: "Whisper Small", detail: "Better quality, slower",
            size: "466 MB", languages: "99 languages",
            engine: .whisper(
                file: "ggml-small.bin",
                url: URL(
                    string:
                        "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin")!
            )),
        SpeechModel(
            id: "whisper-medium", name: "Whisper Medium", detail: "High quality", size: "1.5 GB",
            languages: "99 languages",
            engine: .whisper(
                file: "ggml-medium.bin",
                url: URL(
                    string:
                        "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-medium.bin")!
            )),
        SpeechModel(
            id: "whisper-large", name: "Whisper Large", detail: "Best quality, slowest",
            size: "3 GB", languages: "99 languages",
            engine: .whisper(
                file: "ggml-large-v3.bin",
                url: URL(
                    string:
                        "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3.bin"
                )!)),
        SpeechModel(
            id: "whisper-large-q5", name: "Whisper Large (Q5)",
            detail: "Large at a third of the download", size: "1.1 GB", languages: "99 languages",
            engine: .whisper(
                file: "ggml-large-v3-q5_0.bin",
                url: URL(
                    string:
                        "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-q5_0.bin"
                )!)),
        SpeechModel(
            id: "whisper-turbo", name: "Whisper Turbo", detail: "Fast with good quality",
            size: "1.6 GB", languages: "99 languages",
            engine: .whisper(
                file: "ggml-large-v3-turbo.bin",
                url: URL(
                    string:
                        "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin"
                )!)),
        SpeechModel(
            id: "whisper-turbo-q5", name: "Whisper Turbo (Q5)",
            detail: "Turbo at a third of the download", size: "574 MB", languages: "99 languages",
            engine: .whisper(
                file: "ggml-large-v3-turbo-q5_0.bin",
                url: URL(
                    string:
                        "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin"
                )!)),
    ]
}

/// A small local language model that tidies dictated text.
public struct CleanupModel: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let size: String
    public let file: String
    public let repo: String

    public var url: URL { URL(string: "https://huggingface.co/\(repo)/resolve/main/\(file)")! }

    /// macOS's own on-device model: nothing to download, nothing of ours to run.
    public static let apple = CleanupModel(
        id: "apple-foundation", name: "Apple on-device model", size: "Built in", file: "",
        repo: "")
    public var isApple: Bool { id == Self.apple.id }

    public static let defaultID = "openwhispr-text-edit-2b-v1-q4_k_m"
    public static func named(_ id: String) -> CleanupModel {
        all.first { $0.id == id } ?? all.first { $0.id == defaultID }!
    }

    public static let all: [CleanupModel] = [
        apple,
        CleanupModel(
            id: "qwen3.5-9b-q4_k_m", name: "Qwen3.5 9B", size: "5.5 GB",
            file: "Qwen_Qwen3.5-9B-Q4_K_M.gguf", repo: "bartowski/Qwen_Qwen3.5-9B-GGUF"),
        CleanupModel(
            id: "qwen3.5-4b-q4_k_m", name: "Qwen3.5 4B", size: "2.7 GB",
            file: "Qwen_Qwen3.5-4B-Q4_K_M.gguf", repo: "bartowski/Qwen_Qwen3.5-4B-GGUF"),
        CleanupModel(
            id: "qwen3.5-2b-q4_k_m", name: "Qwen3.5 2B", size: "1.3 GB",
            file: "Qwen_Qwen3.5-2B-Q4_K_M.gguf", repo: "bartowski/Qwen_Qwen3.5-2B-GGUF"),
        CleanupModel(
            id: "ministral-3-8b-instruct-2512-q4_k_m", name: "Ministral 3 8B", size: "5.2 GB",
            file: "Ministral-3-8B-Instruct-2512-Q4_K_M.gguf",
            repo: "mistralai/Ministral-3-8B-Instruct-2512-GGUF"),
        CleanupModel(
            id: "ministral-3-14b-instruct-2512-q4_k_m", name: "Ministral 3 14B", size: "8.2 GB",
            file: "Ministral-3-14B-Instruct-2512-Q4_K_M.gguf",
            repo: "mistralai/Ministral-3-14B-Instruct-2512-GGUF"),
        CleanupModel(
            id: "ministral-3-3b-instruct-2512-q4_k_m", name: "Ministral 3 3B", size: "2.1 GB",
            file: "Ministral-3-3B-Instruct-2512-Q4_K_M.gguf",
            repo: "mistralai/Ministral-3-3B-Instruct-2512-GGUF"),
        CleanupModel(
            id: "gemma-4-12b-it-qat-q4_0", name: "Gemma 4 12B QAT", size: "7.2 GB",
            file: "gemma-4-12b-it-qat-q4_0.gguf", repo: "google/gemma-4-12B-it-qat-q4_0-gguf"),
        CleanupModel(
            id: "gemma-4-e4b-it-q4_k_m", name: "Gemma 4 E4B", size: "5.4 GB",
            file: "google_gemma-4-E4B-it-Q4_K_M.gguf", repo: "bartowski/google_gemma-4-E4B-it-GGUF"),
        CleanupModel(
            id: "gemma-4-e4b-it-qat-q4_0", name: "Gemma 4 E4B QAT", size: "5.2 GB",
            file: "gemma-4-E4B_q4_0-it.gguf", repo: "google/gemma-4-E4B-it-qat-q4_0-gguf"),
        CleanupModel(
            id: "gemma-4-e2b-it-q4_k_m", name: "Gemma 4 E2B", size: "3.5 GB",
            file: "google_gemma-4-E2B-it-Q4_K_M.gguf", repo: "bartowski/google_gemma-4-E2B-it-GGUF"),
        CleanupModel(
            id: "gemma-4-e2b-it-qat-q4_0", name: "Gemma 4 E2B QAT", size: "3.4 GB",
            file: "gemma-4-E2B_q4_0-it.gguf", repo: "google/gemma-4-E2B-it-qat-q4_0-gguf"),
        CleanupModel(
            id: "gemma-3-1b-it-q4_k_m", name: "Gemma 3 1B", size: "0.81 GB",
            file: "google_gemma-3-1b-it-Q4_K_M.gguf", repo: "bartowski/google_gemma-3-1b-it-GGUF"),
        CleanupModel(
            id: "lfm3-1.7b-qad-q4_0", name: "LFM3 1.7B", size: "1.0 GB",
            file: "LFM3-1.7B-QAD-Q4_0.gguf", repo: "LiquidAI/LFM3-1.7B-GGUF"),
        CleanupModel(
            id: "lfm2.5-1.2b-instruct-q4_k_m", name: "LFM2.5 1.2B", size: "0.73 GB",
            file: "LFM2.5-1.2B-Instruct-Q4_K_M.gguf", repo: "LiquidAI/LFM2.5-1.2B-Instruct-GGUF"),
        CleanupModel(
            id: "lfm2.5-8b-a1b-q4_k_m", name: "LFM2.5 8B MoE", size: "4.8 GB",
            file: "LFM2.5-8B-A1B-Q4_K_M.gguf", repo: "LiquidAI/LFM2.5-8B-A1B-GGUF"),
        CleanupModel(
            id: "lfm2-2.6b-q4_k_m", name: "LFM2 2.6B", size: "1.5 GB",
            file: "LFM2-2.6B-Q4_K_M.gguf", repo: "LiquidAI/LFM2-2.6B-GGUF"),
        CleanupModel(
            id: "lfm2.5-350m-q8_0", name: "LFM2.5 350M", size: "0.38 GB",
            file: "LFM2.5-350M-Q8_0.gguf", repo: "LiquidAI/LFM2.5-350M-GGUF"),
        CleanupModel(
            id: "lfm2.5-230m-q8_0", name: "LFM2.5 230M", size: "0.25 GB",
            file: "LFM2.5-230M-Q8_0.gguf", repo: "LiquidAI/LFM2.5-230M-GGUF"),
        CleanupModel(
            id: "openwhispr-text-edit-0.8b-v1-q8_0", name: "OpenWhispr Text Edit 0.8B",
            size: "0.81 GB", file: "openwhispr-text-edit-0.8b-v1-Q8_0.gguf",
            repo: "OpenWhispr/openwhispr-text-edit-0.8b-GGUF"),
        CleanupModel(
            id: "openwhispr-text-edit-2b-v1-q4_k_m", name: "OpenWhispr Text Edit 2B",
            size: "1.3 GB", file: "openwhispr-text-edit-2b-v1-Q4_K_M.gguf",
            repo: "OpenWhispr/openwhispr-text-edit-2b-GGUF"),
        CleanupModel(
            id: "openwhispr-text-edit-4b-v1-q4_k_m", name: "OpenWhispr Text Edit 4B",
            size: "2.7 GB", file: "openwhispr-text-edit-4b-v1-Q4_K_M.gguf",
            repo: "OpenWhispr/openwhispr-text-edit-4b-GGUF"),
    ]
}

/// How a model of a given download size sits in this Mac's memory.
public enum MemoryFit: Equatable, Sendable {
    case comfortable
    /// Runs, but leaves little for other apps.
    case heavy
    case tooBig

    /// The weights plus the cache and runtime (about a quarter more, and 1.5 GB), against how
    /// much of the memory is worth giving to dictation.
    public static func of(size: String, memory: UInt64) -> MemoryFit {
        let parts = size.split(separator: " ")
        guard parts.count == 2, let amount = Double(parts[0]) else { return .comfortable }
        let gigabytes = parts[1] == "GB" ? amount : amount / 1000
        let needed = gigabytes * 1.25 + 1.5
        let total = Double(memory) / 1_073_741_824
        return needed <= total * 0.4 ? .comfortable : needed <= total * 0.65 ? .heavy : .tooBig
    }

    /// What the settings append to a model's name; nothing when it is comfortable.
    public var note: String {
        switch self {
        case .comfortable: ""
        case .heavy: " · heavy for this Mac"
        case .tooBig: " · too big for this Mac"
        }
    }
}
