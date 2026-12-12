import Foundation
import AVFoundation
import Speech

enum TranscribeError: LocalizedError {
    case notAllowed, unavailable, failed(String)

    var errorDescription: String? {
        switch self {
        case .notAllowed: return "Speech recognition is off. Turn it on in Settings › Privacy & Security › Speech Recognition › Recorder."
        case .unavailable: return "Speech recognition isn't available for this language right now. Check the internet connection, or try again later."
        case .failed(let message): return message
        }
    }
}

/// Transcribes a recording with Apple's speech recognition, on the phone where it can.
/// The audio is fed in pieces of 50 seconds, so meetings of any length work.
enum Transcriber {
    static func authorize() async -> Bool {
        await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0 == .authorized) }
        }
    }

    static func transcribe(url: URL, locale: Locale,
                           progress: @escaping @MainActor (Double, [Segment]) -> Void) async throws -> [Segment] {
        guard await authorize() else { throw TranscribeError.notAllowed }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else { throw TranscribeError.unavailable }

        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let total = file.length
        guard total > 0 else { return [] }
        let pieceFrames = AVAudioFramePosition(format.sampleRate * 50)
        let piece = FileManager.default.temporaryDirectory.appendingPathComponent("transcribe-piece.caf")
        defer { try? FileManager.default.removeItem(at: piece) }

        var all: [Segment] = []
        var position: AVAudioFramePosition = 0
        while position < total {
            try Task.checkCancellation()
            let count = AVAudioFrameCount(min(pieceFrames, total - position))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { break }
            file.framePosition = position
            try file.read(into: buffer, frameCount: count)
            try? FileManager.default.removeItem(at: piece)
            do {
                let out = try AVAudioFile(forWriting: piece, settings: format.settings,
                                          commonFormat: format.commonFormat, interleaved: format.isInterleaved)
                try out.write(from: buffer)
            } // the piece file is closed here, before it is read

            let offset = Double(position) / format.sampleRate
            let lines = try await recognize(recognizer, url: piece)
            all += lines.map { Segment(start: offset + $0.start, text: $0.text) }
            position += AVAudioFramePosition(buffer.frameLength)
            if buffer.frameLength == 0 { break }
            await progress(Double(position) / Double(total), all)
        }
        return all
    }

    private static func recognize(_ recognizer: SFSpeechRecognizer, url: URL) async throws -> [(start: TimeInterval, text: String)] {
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        request.addsPunctuation = true

        return try await withCheckedThrowingContinuation { cont in
            var finished = false
            recognizer.recognitionTask(with: request) { result, error in
                if finished { return }
                if let result, result.isFinal {
                    finished = true
                    cont.resume(returning: lines(result.bestTranscription))
                } else if let error = error as NSError? {
                    finished = true
                    // "no speech detected" just means this piece was quiet
                    if error.domain == "kAFAssistantErrorDomain" && [203, 1110].contains(error.code) {
                        cont.resume(returning: [])
                    } else {
                        cont.resume(throwing: TranscribeError.failed("The transcript stopped: \(error.localizedDescription)"))
                    }
                }
            }
        }
    }

    /// Groups words into lines at pauses and sentence ends, each with the time it starts.
    private static func lines(_ t: SFTranscription) -> [(start: TimeInterval, text: String)] {
        var out: [(start: TimeInterval, text: String)] = []
        var words: [String] = []
        var start: TimeInterval = 0
        var lastEnd: TimeInterval = 0
        for s in t.segments {
            let sentenceEnded = words.last.map { $0.hasSuffix(".") || $0.hasSuffix("?") || $0.hasSuffix("!") } ?? false
            if !words.isEmpty && (s.timestamp - lastEnd > 1.0 || words.count >= 30 || (sentenceEnded && words.count >= 8)) {
                out.append((start, words.joined(separator: " ")))
                words = []
            }
            if words.isEmpty { start = s.timestamp }
            words.append(s.substring)
            lastEnd = s.timestamp + s.duration
        }
        if !words.isEmpty { out.append((start, words.joined(separator: " "))) }
        if out.isEmpty && !t.formattedString.isEmpty { out = [(0, t.formattedString)] }
        return out
    }
}
