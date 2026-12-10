import AVFoundation
import Foundation
import Speech

/// Transcribes with the speech model built into macOS 26 (SpeechAnalyzer), in this process.
/// Each language is its own model, which macOS downloads once and keeps up to date.
@MainActor
enum AppleSpeech {
    /// Languages whose model is on this Mac, refreshed at launch and after a download.
    static var installed: Set<String> = []

    /// The user's languages (System Settings order) that Apple's model can transcribe.
    static func locales() async -> [String] {
        guard #available(macOS 26, *), SpeechTranscriber.isAvailable else { return [] }
        var result: [String] = []
        for language in Locale.preferredLanguages {
            if let locale = await SpeechTranscriber.supportedLocale(
                equivalentTo: Locale(identifier: language)),
                !result.contains(locale.identifier)
            {
                result.append(locale.identifier)
            }
        }
        return result
    }

    static func refresh() async {
        guard #available(macOS 26, *) else { return }
        installed = Set(await SpeechTranscriber.installedLocales.map(\.identifier))
    }

    static func install(_ locale: String, progress: (String) -> Void) async throws {
        guard #available(macOS 26, *) else { throw Failure.unavailable }
        let transcriber = SpeechTranscriber(
            locale: Locale(identifier: locale), preset: .transcription)
        if let request = try await AssetInventory.assetInstallationRequest(
            supporting: [transcriber])
        {
            progress("Downloading Apple's speech model…")
            try await request.downloadAndInstall()
        }
        await refresh()
    }

    /// 16 kHz mono samples to text.
    static func transcribe(_ samples: [Float], locale: String) async throws -> String {
        guard #available(macOS 26, *) else { throw Failure.unavailable }
        guard !samples.isEmpty,
            let format = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1,
                interleaved: false),
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))
        else { return "" }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer {
            buffer.floatChannelData?[0].update(from: $0.baseAddress!, count: samples.count)
        }
        let transcriber = SpeechTranscriber(
            locale: Locale(identifier: locale), preset: .transcription)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let wanted =
            await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) ?? format
        let input = try convert(buffer, to: wanted)
        let collect = Task {
            var text = ""
            for try await result in transcriber.results where result.isFinal {
                text += String(result.text.characters)
            }
            return text
        }
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        continuation.yield(AnalyzerInput(buffer: input))
        continuation.finish()
        if let last = try await analyzer.analyzeSequence(stream) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collect.value
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) throws
        -> AVAudioPCMBuffer
    {
        guard buffer.format != format else { return buffer }
        guard let converter = AVAudioConverter(from: buffer.format, to: format),
            let output = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: AVAudioFrameCount(
                    Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate)
                    + 1024)
        else { throw Failure.unavailable }
        var fed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if fed {
                status.pointee = .endOfStream
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        if let error { throw error }
        return output
    }

    enum Failure: LocalizedError {
        case unavailable
        var errorDescription: String? { "Apple's speech model needs macOS 26." }
    }
}
