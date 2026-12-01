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

    private let engine = AVAudioEngine()
    private var ringBuffer: [Float] = []
    private var sessionStartDate: Date?
    private var elapsedTimer: Task<Void, Never>?
    private var stabilityCandidate: ChordSymbol?
    private var stabilityCount = 0

    func toggleListening() async {
        if isListening {
            stop()
        } else {
            await start()
        }
    }

    func start() async {
        errorMessage = nil
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else {
            permissionDenied = true
            errorMessage = "Microphone access is required for real-time chord detection."
            return
        }

        permissionDenied = false
        ringBuffer.removeAll(keepingCapacity: true)
        chordHistory.removeAll()
        currentChord = nil
        currentBassPitchClass = nil
        currentBassMidiNote = nil
        currentMidiNotes = []
        confidence = 0
        elapsedSeconds = 0
        sessionStartDate = Date()

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            let sampleRate = format.sampleRate

            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                guard let channelData = buffer.floatChannelData?[0] else { return }
                let count = Int(buffer.frameLength)
                let copied = Array(UnsafeBufferPointer(start: channelData, count: count))
                Task { @MainActor [weak self] in
                    self?.processIncoming(samples: copied, sampleRate: sampleRate)
                }
            }

            engine.prepare()
            try engine.start()
            isListening = true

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
        isListening = false
        elapsedTimer?.cancel()
        elapsedTimer = nil
        inputLevel = 0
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
