//
//  MidiScoreSynthEngine.swift
//  BigNote
//

import AVFoundation
import Foundation
import os

nonisolated enum PianoVoicePreset: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case concertGrand = "concertGrand"
    case warmUpright = "warmUpright"
    case studioRhodes = "studioRhodes"
    case feltPiano = "feltPiano"

    static let storageKey = "bignote.pianoVoice"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .concertGrand: "Concert Grand"
        case .warmUpright: "Warm Upright"
        case .studioRhodes: "Studio Rhodes"
        case .feltPiano: "Felt Piano"
        }
    }

    var shortName: String {
        switch self {
        case .concertGrand: "Grand"
        case .warmUpright: "Upright"
        case .studioRhodes: "Rhodes"
        case .feltPiano: "Felt"
        }
    }

    var systemImage: String {
        switch self {
        case .concertGrand: "pianokeys.inverse"
        case .warmUpright: "music.note"
        case .studioRhodes: "sparkles"
        case .feltPiano: "cloud.fill"
        }
    }
}

/// Real-time 32-voice polyphonic piano synthesizer backed by AVAudioSourceNode.
/// Zero external asset dependencies, stereo key-position panning, and selectable piano voices.
private nonisolated struct SynthVoice: Sendable {
    var active = false
    var frequency: Double = 440.0
    var phase: Double = 0
    var age: Double = 0
    var duration: Double = 1.0
    var amplitude: Float = 0.25
    var panLeft: Float = 0.7
    var panRight: Float = 0.7
    var brightness: Float = 1.0
}

private nonisolated struct SynthState: Sendable {
    var voices: [SynthVoice] = Array(repeating: SynthVoice(), count: 32)
    var masterVolume: Float = 0.85
    var preset: PianoVoicePreset = .concertGrand
}

@MainActor
final class MidiScoreSynthEngine {
    static let shared = MidiScoreSynthEngine()

    private let lock = OSAllocatedUnfairLock(initialState: SynthState())
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private var isConfigured = false

    var volume: Float {
        get { lock.withLock { $0.masterVolume } }
        set { lock.withLock { $0.masterVolume = max(0, min(1, newValue)) } }
    }

    var preset: PianoVoicePreset {
        get { lock.withLock { $0.preset } }
        set { lock.withLock { $0.preset = newValue } }
    }

    private init() {}

    func startIfNeeded() {
        configureIfNeeded()
        if !engine.isRunning {
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
                try AVAudioSession.sharedInstance().setActive(true)
                try engine.start()
            } catch {
                // Gracefully ignore audio session failures on headless simulators.
            }
        }
    }

    func triggerNote(midi: Int, velocity: Int = 92, duration: Double = 0.9) {
        startIfNeeded()
        let clampedMidi = max(21, min(108, midi))
        let freq = 440.0 * pow(2.0, Double(clampedMidi - 69) / 12.0)
        let velNorm = Float(max(20, min(127, velocity))) / 127.0
        // Stereo panorama: low bass leans slightly left, high treble leans slightly right.
        let pan = Float(max(0.22, min(0.78, Double(clampedMidi - 21) / 87.0 * 0.56 + 0.22)))
        let panL = cos(pan * .pi * 0.5)
        let panR = sin(pan * .pi * 0.5)

        lock.withLock { state in
            // Pick an inactive voice, or steal the oldest active voice.
            var targetIdx = 0
            var oldestAge = -1.0
            for i in 0..<state.voices.count {
                if !state.voices[i].active {
                    targetIdx = i
                    break
                }
                if state.voices[i].age > oldestAge {
                    oldestAge = state.voices[i].age
                    targetIdx = i
                }
            }
            state.voices[targetIdx] = SynthVoice(
                active: true,
                frequency: freq,
                phase: 0,
                age: 0,
                duration: max(0.14, min(4.5, duration)),
                amplitude: 0.24 * velNorm,
                panLeft: panL,
                panRight: panR,
                brightness: 0.55 + 0.55 * velNorm
            )
        }
    }

    func allNotesOff() {
        lock.withLock { state in
            for i in 0..<state.voices.count {
                state.voices[i].active = false
            }
        }
    }

    private func configureIfNeeded() {
        guard !isConfigured else { return }
        let sampleRate = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }

        let lockRef = self.lock
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let leftPtr = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let rightPtr = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }

            let dt = 1.0 / sampleRate
            let twoPi = 2.0 * Double.pi

            lockRef.withLock { state in
                let master = state.masterVolume
                let currentPreset = state.preset

                for f in 0..<Int(frameCount) {
                    var sumL: Float = 0
                    var sumR: Float = 0

                    for i in 0..<state.voices.count {
                        guard state.voices[i].active else { continue }
                        let age = state.voices[i].age
                        let dur = state.voices[i].duration
                        let releaseLen = 0.22

                        if age >= dur + releaseLen {
                            state.voices[i].active = false
                            continue
                        }

                        let ph = state.voices[i].phase
                        let freq = state.voices[i].frequency
                        let bright = state.voices[i].brightness

                        // Voice-specific harmonic timbre & envelope.
                        let attackTime: Double
                        let decayRate: Double
                        let h2: Double
                        let h3: Double
                        let h4: Double

                        switch currentPreset {
                        case .concertGrand:
                            attackTime = 0.008
                            decayRate = 1.35 + (freq / 1200.0)
                            h2 = 0.38 * Double(bright) * exp(-age * 2.2)
                            h3 = 0.16 * Double(bright) * exp(-age * 3.8)
                            h4 = 0.06 * Double(bright) * exp(-age * 5.5)
                        case .warmUpright:
                            attackTime = 0.012
                            decayRate = 1.65 + (freq / 1400.0)
                            h2 = 0.30 * Double(bright) * exp(-age * 2.8)
                            h3 = 0.12 * Double(bright) * exp(-age * 4.5)
                            h4 = 0.03 * exp(-age * 6.0)
                        case .studioRhodes:
                            attackTime = 0.006
                            decayRate = 1.10
                            h2 = 0.18 * exp(-age * 3.0)
                            h3 = 0.04 * exp(-age * 5.0)
                            // Bell tine shimmer near attack
                            h4 = 0.14 * Double(bright) * exp(-age * 9.5)
                        case .feltPiano:
                            attackTime = 0.022
                            decayRate = 1.85
                            h2 = 0.14 * exp(-age * 3.6)
                            h3 = 0.03 * exp(-age * 5.5)
                            h4 = 0.0
                        }

                        let attack = min(1.0, age / attackTime)
                        let decay = exp(-age * decayRate)
                        let release: Double = age > dur ? max(0, 1.0 - (age - dur) / releaseLen) : 1.0
                        let env = Float(attack * decay * release)

                        let s1 = sin(ph)
                        let s2 = h2 > 0.001 ? h2 * sin(ph * 2.002) : 0.0
                        let s3 = h3 > 0.001 ? h3 * sin(ph * 3.005) : 0.0
                        let s4 = h4 > 0.001 ? h4 * sin(ph * (currentPreset == .studioRhodes ? 7.0 : 4.01)) : 0.0

                        let sample = Float(s1 + s2 + s3 + s4) * env * state.voices[i].amplitude
                        sumL += sample * state.voices[i].panLeft
                        sumR += sample * state.voices[i].panRight

                        state.voices[i].phase += twoPi * freq * dt
                        if state.voices[i].phase > twoPi * 1024 {
                            state.voices[i].phase.formTruncatingRemainder(dividingBy: twoPi)
                        }
                        state.voices[i].age = age + dt
                    }

                    // Soft musical limiter prevents clipping on dense 10-finger chords.
                    leftPtr[f] = tanh(sumL * master * 1.35)
                    rightPtr[f] = tanh(sumR * master * 1.35)
                }
            }
            return noErr
        }

        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        sourceNode = node
        isConfigured = true
    }
}
