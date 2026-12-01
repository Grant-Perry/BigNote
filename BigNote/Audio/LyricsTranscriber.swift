//
//  LyricsTranscriber.swift
//  BigNote
//

import Foundation
import Speech

nonisolated struct TranscribedLyricSegment: Sendable {
    let startTime: Double
    let endTime: Double
    let text: String
    let languageCode: String
}

enum LyricsTranscriber {
    static func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    /// Runs on-device speech recognition on an audio file and groups word timestamps into karaoke lines.
    static func transcribeLyrics(
        from audioURL: URL,
        localeIdentifier: String = Locale.current.identifier
    ) async throws -> [TranscribedLyricSegment] {
        if SFSpeechRecognizer.authorizationStatus() != .authorized {
            let granted = await requestAuthorization()
            guard granted else { return [] }
        }

        let locale = Locale(identifier: localeIdentifier)
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            return []
        }

        let request = SFSpeechURLRecognitionRequest(url: audioURL)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        return try await withCheckedThrowingContinuation { continuation in
            var resumed = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !resumed else { return }
                if let error {
                    resumed = true
                    continuation.resume(throwing: error)
                    return
                }
                guard let result, result.isFinal else { return }
                resumed = true

                let segments = result.bestTranscription.segments
                var lines: [TranscribedLyricSegment] = []
                var bufferWords: [String] = []
                var lineStart: Double = 0
                var lineEnd: Double = 0

                for seg in segments {
                    if bufferWords.isEmpty {
                        lineStart = seg.timestamp
                    }
                    let gap = seg.timestamp - lineEnd
                    if !bufferWords.isEmpty && (gap > 1.35 || bufferWords.count >= 8) {
                        lines.append(
                            TranscribedLyricSegment(
                                startTime: lineStart,
                                endTime: max(lineEnd, lineStart + 0.6),
                                text: bufferWords.joined(separator: " "),
                                languageCode: localeIdentifier
                            )
                        )
                        bufferWords = []
                        lineStart = seg.timestamp
                    }
                    bufferWords.append(seg.substring)
                    lineEnd = seg.timestamp + seg.duration
                }

                if !bufferWords.isEmpty {
                    lines.append(
                        TranscribedLyricSegment(
                            startTime: lineStart,
                            endTime: max(lineEnd, lineStart + 0.8),
                            text: bufferWords.joined(separator: " "),
                            languageCode: localeIdentifier
                        )
                    )
                }

                continuation.resume(returning: lines)
            }
        }
    }
}
