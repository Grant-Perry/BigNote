//
//  LiveMicEngine.swift
//  BigNote
//

import AVFoundation
import Foundation
import Observation

nonisolated struct LiveChordHistoryItem: Identifiable, Sendable, Hashable {
    let id = UUID()
    let timestamp: Double
    var duration: Double
    let symbol: ChordSymbol
    let bassPitchClass: PitchClass
    let bassMidiNote: Int?
    let activeMidiNotes: [Int]
    let confidence: Double
}

/// Thread-safe background WAV writer so mic tap buffers stream to disk without blocking audio or UI.
private nonisolated final class LiveAudioFileRecorder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.grantperry.bignote.live-wav-writer", qos: .utility)
    private var file: AVAudioFile?
    private var outputURL: URL?

    func begin(url: URL, format: AVAudioFormat) {
        queue.sync {
            if FileManager.default.fileExists(atPath: url.path) {
                try? FileManager.default.removeItem(at: url)
            }
            // Write standard 32-bit float PCM WAV matching the input tap format.
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
            self.file = try? AVAudioFile(
                forWriting: url,
                settings: settings,
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
            self.outputURL = url
        }
    }

    func append(samples: [Float], sampleRate: Double) {
        guard !samples.isEmpty else { return }
        queue.async { [weak self] in
            guard let self, let file = self.file else { return }
            guard let monoFmt = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: sampleRate,
                channels: 1,
                interleaved: false
            ),
            let buf = AVAudioPCMBuffer(pcmFormat: monoFmt, frameCapacity: AVAudioFrameCount(samples.count)) else {
                return
            }
            buf.frameLength = AVAudioFrameCount(samples.count)
            if let dst = buf.floatChannelData?[0] {
                samples.withUnsafeBufferPointer { src in
                    if let base = src.baseAddress {
                        dst.update(from: base, count: samples.count)
                    }
                }
                try? file.write(from: buf)
            }
        }
    }

    func finish() -> URL? {
        queue.sync {
            let url = self.outputURL
            self.file = nil // Closing AVAudioFile flushes WAV header lengths cleanly.
            self.outputURL = nil
            return url
        }
    }
}

@MainActor
@Observable
final class LiveMicEngine {
    var isListening = false
    var permissionDenied = false
    var errorMessage: String?
    var currentChord: ChordSymbol?
    var currentBassPitchClass: PitchClass?
    var currentBassMidiNote: Int?
    var currentMidiNotes: [Int] = []
    var confidence: Double = 0
    var chromaBins: [Float] = Array(repeating: 0, count: 12)
    var inputLevel: Float = 0
    var elapsedSeconds: Double = 0
    var chordHistory: [LiveChordHistoryItem] = []
    var hasRecordedAudio = false

    private let engine = AVAudioEngine()
    private let recorder = LiveAudioFileRecorder()
    private var activeRecordingFileName: String?
    private var ringBuffer: [Float] = []
    private var sessionStartDate: Date?
    private var elapsedTimer: Task<Void, Never>?
    private var stabilityCandidate: ChordSymbol?
    private var stabilityCount = 0

    func toggleListening(allowMixingWithPlayback: Bool = true) async {
        if isListening {
            stop()
        } else {
            await start(allowMixingWithPlayback: allowMixingWithPlayback)
        }
    }

    func start(allowMixingWithPlayback: Bool = true) async {
        errorMessage = nil
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else {
            permissionDenied = true
            errorMessage = "Microphone access is required for real-time capture."
            return
        }

        permissionDenied = false
        discardUnsavedRecording()
        ringBuffer.removeAll(keepingCapacity: true)
        chordHistory.removeAll()
        currentChord = nil
        currentBassPitchClass = nil
        currentBassMidiNote = nil
        currentMidiNotes = []
        confidence = 0
        elapsedSeconds = 0
        hasRecordedAudio = false
        sessionStartDate = Date()

        do {
            let session = AVAudioSession.sharedInstance()
            var opts: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .allowBluetoothHFP]
            if allowMixingWithPlayback {
                opts.insert(.mixWithOthers)
            }
            try session.setCategory(.playAndRecord, mode: .measurement, options: opts)
            try session.setActive(true)

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            let sampleRate = format.sampleRate

            let fileName = "live-\(UUID().uuidString).wav"
            let recURL = SongAudioStorage.fileURL(for: fileName)
            activeRecordingFileName = fileName
            recorder.begin(url: recURL, format: format)

            let recorderRef = self.recorder
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                guard let channelData = buffer.floatChannelData?[0] else { return }
                let count = Int(buffer.frameLength)
                guard count > 0 else { return }
                let copied = Array(UnsafeBufferPointer(start: channelData, count: count))
                recorderRef.append(samples: copied, sampleRate: sampleRate)
                Task { @MainActor [weak self] in
                    self?.processIncoming(samples: copied, sampleRate: sampleRate)
                }
            }

            engine.prepare()
            try engine.start()
            isListening = true
            hasRecordedAudio = true

            elapsedTimer?.cancel()
            elapsedTimer = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard let self, self.isListening, let start = self.sessionStartDate else { break }
                    let now = Date().timeIntervalSince(start)
                    self.elapsedSeconds = now
                    if !self.chordHistory.isEmpty {
                        let lastIdx = self.chordHistory.count - 1
                        self.chordHistory[lastIdx].duration = max(0.4, now - self.chordHistory[lastIdx].timestamp)
                    }
                }
            }
        } catch {
            errorMessage = error.localizedDescription
            stop()
        }
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        _ = recorder.finish()
        isListening = false
        elapsedTimer?.cancel()
        elapsedTimer = nil
        inputLevel = 0
    }

    /// Stops recording, flushes the WAV file to disk, and returns the persisted filename inside SongAudioStorage.
    func finalizeRecordingFileName() -> String? {
        if isListening {
            stop()
        } else {
            _ = recorder.finish()
        }
        guard let fileName = activeRecordingFileName else { return nil }
        let url = SongAudioStorage.fileURL(for: fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            activeRecordingFileName = nil
            return nil
        }
        // Ownership transfers to the saved Song.
        activeRecordingFileName = nil
        hasRecordedAudio = false
        return fileName
    }

    func discardUnsavedRecording() {
        _ = recorder.finish()
        if let fileName = activeRecordingFileName {
            let url = SongAudioStorage.fileURL(for: fileName)
            try? FileManager.default.removeItem(at: url)
            activeRecordingFileName = nil
        }
        hasRecordedAudio = false
    }

    private func processIncoming(samples: [Float], sampleRate: Double) {
        ringBuffer.append(contentsOf: samples)
        // 6144 samples (~128ms at 48kHz), zero-padded to 8192 FFT bins for sharp low-bass resolution.
        let targetWindow = 6144
        guard ringBuffer.count >= targetWindow else { return }

        let frameSamples = Array(ringBuffer.suffix(targetWindow))
        if ringBuffer.count > targetWindow * 2 {
            ringBuffer.removeFirst(ringBuffer.count - targetWindow)
        }

        let chromaResult = ChromaAnalyzer.analyzeFrame(samples: frameSamples, sampleRate: sampleRate, fftSize: 8192)
        inputLevel = min(1.0, chromaResult.rmsEnergy * 10.0)
        chromaBins = chromaResult.chroma

        let estimate = ChromaAnalyzer.matchChord(frame: chromaResult, extendedVocabulary: true)
        confidence = estimate.confidence

        guard let detected = estimate.symbol else { return }

        // Require 2 consecutive matching windows to prevent transient noise flicker.
        if detected == stabilityCandidate {
            stabilityCount += 1
        } else {
            stabilityCandidate = detected
            stabilityCount = 1
        }

        if stabilityCount >= 2 {
            let ts = sessionStartDate.map { Date().timeIntervalSince($0) } ?? 0
            let stableBass = estimate.bassPitchClass ?? detected.effectiveBass
            currentBassPitchClass = stableBass
            currentBassMidiNote = estimate.bassMidiNote
            currentMidiNotes = estimate.activeMidiNotes

            if currentChord != detected {
                currentChord = detected
                if !chordHistory.isEmpty {
                    let prevIdx = chordHistory.count - 1
                    chordHistory[prevIdx].duration = max(0.35, ts - chordHistory[prevIdx].timestamp)
                }
                chordHistory.append(
                    LiveChordHistoryItem(
                        timestamp: ts,
                        duration: 1.0,
                        symbol: detected,
                        bassPitchClass: stableBass,
                        bassMidiNote: estimate.bassMidiNote,
                        activeMidiNotes: estimate.activeMidiNotes.isEmpty ? detected.auditionMidiNotes() : estimate.activeMidiNotes,
                        confidence: estimate.confidence
                    )
                )
            }
        }
    }
}
