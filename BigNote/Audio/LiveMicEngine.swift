//
//  LiveMicEngine.swift
//  BigNote
//

import Accelerate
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

nonisolated struct LiveMicFrameUpdate: Sendable {
    let inputLevel: Float
    let chromaBins: [Float]
    let estimate: ChordEstimate
}

/// Off-main-thread DSP pipeline for live mic audio: fast-start ring buffer, adaptive EMA chroma
/// smoothing (resists drum/vocal transients while snapping quickly on real chord changes),
/// and perceptual dB metering.
nonisolated final class LiveMicDSPProcessor: @unchecked Sendable {
    private var ringBuffer: [Float] = []
    private var smoothedChroma: [Float] = Array(repeating: 0, count: 12)
    private var hasSmoothedChroma = false
    private var silentFrameStreak = 0

    func reset() {
        ringBuffer.removeAll(keepingCapacity: true)
        smoothedChroma = Array(repeating: 0, count: 12)
        hasSmoothedChroma = false
        silentFrameStreak = 0
    }

    func process(
        samples: [Float],
        sampleRate: Double,
        extendedVocabulary: Bool = true
    ) -> LiveMicFrameUpdate? {
        guard !samples.isEmpty, sampleRate > 0 else { return nil }
        ringBuffer.append(contentsOf: samples)

        // Fast-start at ~85ms so the first chord lands on the roll immediately after hitting Listen,
        // then grow smoothly to ~170ms (8192 samples @ 48kHz) for sharp low-bass pitch resolution.
        let minWindow = max(2048, min(4096, Int((sampleRate * 0.085).rounded())))
        let targetWindow = max(4096, min(8192, Int((sampleRate * 0.17).rounded())))
        guard ringBuffer.count >= minWindow else { return nil }

        let windowLen = min(targetWindow, ringBuffer.count)
        let frameSamples = Array(ringBuffer.suffix(windowLen))
        if ringBuffer.count > targetWindow * 2 {
            ringBuffer.removeFirst(ringBuffer.count - targetWindow)
        }

        let rawFrame = ChromaAnalyzer.analyzeFrame(samples: frameSamples, sampleRate: sampleRate, fftSize: 8192)

        // Perceptual dB meter (-62 dBFS -> 0.0, -10 dBFS -> 1.0) so quiet room music reads alive.
        let db = 20.0 * log10(max(rawFrame.rmsEnergy, 1e-6))
        let level = max(0.0, min(1.0, (db + 62.0) / 52.0))

        if rawFrame.rmsEnergy < 0.0004 || rawFrame.spectralFlatness > 0.56 {
            silentFrameStreak += 1
            if silentFrameStreak >= 4 {
                smoothedChroma = Array(repeating: 0, count: 12)
                hasSmoothedChroma = false
            }
            let silentEstimate = ChordEstimate(
                symbol: nil,
                bassPitchClass: nil,
                bassMidiNote: nil,
                activeMidiNotes: [],
                confidence: 0,
                chroma: smoothedChroma
            )
            return LiveMicFrameUpdate(inputLevel: level, chromaBins: smoothedChroma, estimate: silentEstimate)
        }

        silentFrameStreak = 0

        // Adaptive EMA smoothing on the 12-bin chromagram:
        // steady chords smooth through snare hits/vocals; sharp harmonic shifts snap fast.
        let incoming = rawFrame.chroma
        if !hasSmoothedChroma {
            smoothedChroma = incoming
            hasSmoothedChroma = true
        } else {
            var similarity: Float = 0
            vDSP_dotpr(smoothedChroma, 1, incoming, 1, &similarity, 12)
            let alpha: Float = similarity < 0.65 ? 0.78 : 0.45
            let invAlpha = 1.0 - alpha
            for i in 0..<12 {
                smoothedChroma[i] = alpha * incoming[i] + invAlpha * smoothedChroma[i]
            }
        }

        var maxC: Float = 0
        vDSP_maxv(smoothedChroma, 1, &maxC, 12)
        let peakNormalized: [Float] = maxC > 1e-5
            ? smoothedChroma.map { $0 / maxC }
            : Array(repeating: 0, count: 12)

        var normSq: Float = 0
        vDSP_svesq(smoothedChroma, 1, &normSq, 12)
        let norm = sqrt(normSq)
        var l2Smoothed = smoothedChroma
        if norm > 1e-5 {
            var inv = 1.0 / norm
            vDSP_vsmul(smoothedChroma, 1, &inv, &l2Smoothed, 1, 12)
            smoothedChroma = l2Smoothed
        }

        let smoothedFrame = ChromaFrameResult(
            chroma: l2Smoothed,
            peakNormalizedChroma: peakNormalized,
            bassPitchClass: rawFrame.bassPitchClass,
            bassMidiNote: rawFrame.bassMidiNote,
            bassStrength: rawFrame.bassStrength,
            activeMidiNotes: rawFrame.activeMidiNotes,
            rmsEnergy: rawFrame.rmsEnergy,
            spectralFlatness: rawFrame.spectralFlatness
        )

        let estimate = ChromaAnalyzer.matchChord(frame: smoothedFrame, extendedVocabulary: extendedVocabulary)
        return LiveMicFrameUpdate(inputLevel: level, chromaBins: l2Smoothed, estimate: estimate)
    }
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
            // Write standard 32-bit float PCM WAV matching the input tap sample rate.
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
    var extendedVocabulary = true

    private let engine = AVAudioEngine()
    private let recorder = LiveAudioFileRecorder()
    private let dspQueue = DispatchQueue(label: "com.grantperry.bignote.live-dsp", qos: .userInitiated)
    private let dspProcessor = LiveMicDSPProcessor()
    private var activeRecordingFileName: String?
    private var activeSessionID = UUID()
    private var sessionStartDate: Date?
    private var elapsedTimer: Task<Void, Never>?
    private var interruptionObserver: NSObjectProtocol?

    private struct CoreChordKey: Equatable {
        let root: PitchClass
        let quality: ChordQuality
    }

    private var stabilityCore: CoreChordKey?
    private var stabilityCount = 0
    private var bassCandidate: PitchClass?
    private var bassStabilityCount = 0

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
        stop()
        discardUnsavedRecording()

        let newSessionID = UUID()
        activeSessionID = newSessionID
        chordHistory.removeAll()
        currentChord = nil
        currentBassPitchClass = nil
        currentBassMidiNote = nil
        currentMidiNotes = []
        confidence = 0
        chromaBins = Array(repeating: 0, count: 12)
        inputLevel = 0
        elapsedSeconds = 0
        hasRecordedAudio = false
        stabilityCore = nil
        stabilityCount = 0
        bassCandidate = nil
        bassStabilityCount = 0
        sessionStartDate = Date()

        let dspRef = self.dspProcessor
        dspQueue.sync {
            dspRef.reset()
        }

        do {
            let session = AVAudioSession.sharedInstance()
            // Use .default mode (NOT .measurement) so iOS keeps normal hardware mic preamp gain
            // and its built-in high-pass filter without enabling voice-chat echo cancellation.
            // Use .allowBluetoothA2DP (NOT HFP) so Bluetooth playback stays crisp stereo while the
            // iPhone's full-bandwidth 48kHz built-in microphone captures the room.
            var opts: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .allowBluetoothA2DP]
            if allowMixingWithPlayback {
                opts.insert(.mixWithOthers)
            }
            try session.setCategory(.playAndRecord, mode: .default, options: opts)
            try? session.setPreferredSampleRate(48_000)
            try? session.setPreferredIOBufferDuration(0.04)
            try session.setActive(true)
            if session.isInputGainSettable, session.inputGain < 0.9 {
                try? session.setInputGain(1.0)
            }

            // Reset the engine after activating the session so inputNode reflects the live hardware
            // format even after returning from .playback (SongPlayer / ChordSynthPlayer).
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            engine.reset()

            let input = engine.inputNode
            let rawFormat = input.outputFormat(forBus: 0)
            let format = (rawFormat.sampleRate > 0 && rawFormat.channelCount > 0)
                ? rawFormat
                : input.inputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                throw NSError(
                    domain: "BigNote.LiveMic",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: "Microphone input is unavailable on the current audio route."]
                )
            }
            let sampleRate = format.sampleRate

            let fileName = "live-\(UUID().uuidString).wav"
            let recURL = SongAudioStorage.fileURL(for: fileName)
            activeRecordingFileName = fileName
            recorder.begin(url: recURL, format: format)

            let recorderRef = self.recorder
            let analysisQueue = self.dspQueue
            let extVocab = self.extendedVocabulary

            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                guard let channelData = buffer.floatChannelData else { return }
                let count = Int(buffer.frameLength)
                guard count > 0 else { return }

                let channels = Int(buffer.format.channelCount)
                let mono: [Float]
                if channels <= 1 {
                    mono = Array(UnsafeBufferPointer(start: channelData[0], count: count))
                } else {
                    var mixed = Array(repeating: Float(0), count: count)
                    let scale = 1.0 / Float(channels)
                    for ch in 0..<channels {
                        let ptr = channelData[ch]
                        for i in 0..<count {
                            mixed[i] += ptr[i] * scale
                        }
                    }
                    mono = mixed
                }

                recorderRef.append(samples: mono, sampleRate: sampleRate)

                analysisQueue.async {
                    guard let update = dspRef.process(
                        samples: mono,
                        sampleRate: sampleRate,
                        extendedVocabulary: extVocab
                    ) else { return }
                    Task { @MainActor [weak self] in
                        self?.apply(update: update, sessionID: newSessionID)
                    }
                }
            }

            engine.prepare()
            try engine.start()
            isListening = true
            hasRecordedAudio = true
            installInterruptionObserver()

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
        activeSessionID = UUID()
        removeInterruptionObserver()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        _ = recorder.finish()
        isListening = false
        elapsedTimer?.cancel()
        elapsedTimer = nil
        inputLevel = 0
        stabilityCore = nil
        stabilityCount = 0
        bassCandidate = nil
        bassStabilityCount = 0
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

    private func apply(update: LiveMicFrameUpdate, sessionID: UUID) {
        guard isListening, sessionID == activeSessionID else { return }

        inputLevel = update.inputLevel
        chromaBins = update.chromaBins
        let estimate = update.estimate
        confidence = estimate.confidence

        guard let detected = estimate.symbol else { return }

        let core = CoreChordKey(root: detected.root, quality: detected.quality)
        if core == stabilityCore {
            stabilityCount += 1
        } else {
            stabilityCore = core
            stabilityCount = 1
        }

        // Land the very first chord immediately (~100ms) once confident; require 2 consecutive
        // core-harmony windows on subsequent changes so slash-bass wobble never blocks detection.
        let requiredCount = (currentChord == nil && estimate.confidence >= 0.34) ? 1 : 2
        guard stabilityCount >= requiredCount else { return }

        let ts = sessionStartDate.map { Date().timeIntervalSince($0) } ?? 0
        let stableBass = estimate.bassPitchClass ?? detected.effectiveBass
        currentBassPitchClass = stableBass
        currentBassMidiNote = estimate.bassMidiNote
        currentMidiNotes = estimate.activeMidiNotes

        let currentCore = currentChord.map { CoreChordKey(root: $0.root, quality: $0.quality) }
        if currentCore != core {
            bassCandidate = detected.bass
            bassStabilityCount = 1
            commitChord(detected, bass: stableBass, estimate: estimate, timestamp: ts)
        } else if currentChord?.bass != detected.bass {
            // Same chord harmony, new slash bass: require 2 consecutive windows before splitting.
            if bassCandidate == detected.bass {
                bassStabilityCount += 1
            } else {
                bassCandidate = detected.bass
                bassStabilityCount = 1
            }
            if bassStabilityCount >= 2 {
                commitChord(detected, bass: stableBass, estimate: estimate, timestamp: ts)
            }
        }
    }

    private func commitChord(
        _ detected: ChordSymbol,
        bass: PitchClass,
        estimate: ChordEstimate,
        timestamp: Double
    ) {
        currentChord = detected
        if !chordHistory.isEmpty {
            let prevIdx = chordHistory.count - 1
            chordHistory[prevIdx].duration = max(0.35, timestamp - chordHistory[prevIdx].timestamp)
        }
        chordHistory.append(
            LiveChordHistoryItem(
                timestamp: timestamp,
                duration: 1.0,
                symbol: detected,
                bassPitchClass: bass,
                bassMidiNote: estimate.bassMidiNote,
                activeMidiNotes: estimate.activeMidiNotes.isEmpty ? detected.auditionMidiNotes() : estimate.activeMidiNotes,
                confidence: estimate.confidence
            )
        )
    }

    private func installInterruptionObserver() {
        removeInterruptionObserver()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            guard let userInfo = notification.userInfo,
                  let rawType = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
            Task { @MainActor [weak self] in
                guard let self, self.isListening else { return }
                if type == .began {
                    self.stop()
                    self.errorMessage = "Listening paused by an audio interruption. Tap Listen to resume."
                }
            }
        }
    }

    private func removeInterruptionObserver() {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
            interruptionObserver = nil
        }
    }
}
