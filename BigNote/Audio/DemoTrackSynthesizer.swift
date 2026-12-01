//
//  DemoTrackSynthesizer.swift
//  BigNote
//

import AVFoundation
import Foundation

nonisolated struct DemoSongSeed: Sendable {
    let title: String
    let artist: String
    let bpm: Double
    let keyRoot: PitchClass
    let keyIsMinor: Bool
    let colorSeed: Int
    let progression: [ChordSymbol]
    let lyrics: [(bar: Int, text: String)]
}

nonisolated enum DemoTrackSynthesizer {
    static let seeds: [DemoSongSeed] = [
        DemoSongSeed(
            title: "Midnight Rhodes",
            artist: "BigNote Studio • Neo-Soul",
            bpm: 92,
            keyRoot: .f,
            keyIsMinor: false,
            colorSeed: 1,
            progression: [
                ChordSymbol(root: .g, quality: .minor9, bass: nil),
                ChordSymbol(root: .c, quality: .dominant13, bass: nil),
                ChordSymbol(root: .f, quality: .major9, bass: nil),
                ChordSymbol(root: .d, quality: .minor7, bass: nil),
                ChordSymbol(root: .g, quality: .minor7, bass: nil),
                ChordSymbol(root: .c, quality: .dominant7, bass: nil),
                ChordSymbol(root: .a, quality: .minor7, bass: nil),
                ChordSymbol(root: .d, quality: .dominant7, bass: nil)
            ],
            lyrics: [
                (1, "Soft neon rain on the studio glass"),
                (3, "Every warm seventh letting the moment last"),
                (5, "Slow down the tempo, loop the groove"),
                (7, "Find the pocket and let the fingers move")
            ]
        ),
        DemoSongSeed(
            title: "Copper Acoustic",
            artist: "BigNote Studio • Capo Folk",
            bpm: 108,
            keyRoot: .gSharp,
            keyIsMinor: false,
            colorSeed: 5,
            progression: [
                ChordSymbol(root: .gSharp, quality: .major, bass: nil),
                ChordSymbol(root: .dSharp, quality: .major, bass: nil),
                ChordSymbol(root: .f, quality: .minor7, bass: nil),
                ChordSymbol(root: .cSharp, quality: .major, bass: nil),
                ChordSymbol(root: .gSharp, quality: .major, bass: nil),
                ChordSymbol(root: .dSharp, quality: .major, bass: .g),
                ChordSymbol(root: .f, quality: .minor, bass: nil),
                ChordSymbol(root: .cSharp, quality: .add9, bass: nil)
            ],
            lyrics: [
                (1, "Capo on the first fret opens up the key"),
                (3, "Flat chords turn to cowboy shapes effortlessly"),
                (5, "Strum through the chorus, lock bar five to eight"),
                (7, "BigNote tracks every voicing while you create")
            ]
        ),
        DemoSongSeed(
            title: "Velvet Skyline",
            artist: "BigNote Studio • Indie Rock",
            bpm: 118,
            keyRoot: .a,
            keyIsMinor: true,
            colorSeed: 9,
            progression: [
                ChordSymbol(root: .a, quality: .minor, bass: nil),
                ChordSymbol(root: .f, quality: .major7, bass: nil),
                ChordSymbol(root: .c, quality: .major, bass: nil),
                ChordSymbol(root: .g, quality: .sus4, bass: nil),
                ChordSymbol(root: .a, quality: .minor7, bass: nil),
                ChordSymbol(root: .f, quality: .major, bass: nil),
                ChordSymbol(root: .d, quality: .minor7, bass: nil),
                ChordSymbol(root: .e, quality: .dominant7, bass: nil)
            ],
            lyrics: [
                (1, "City lights shimmer across the bay"),
                (3, "Mute the other stems and take the lead away"),
                (5, "Drop the pitch a half-step, match your guitar"),
                (7, "Every chord locked tightly to the bar")
            ]
        )
    ]

    /// Synthesizes a clean musical WAV file for a demo seed and returns its filename + rich metadata.
    static func synthesizeWAV(for seed: DemoSongSeed) throws -> (fileName: String, duration: Double, waveform: [Float]) {
        let sampleRate: Double = 44_100
        let beatDur = 60.0 / seed.bpm
        let barDur = beatDur * 4.0
        let totalDuration = barDur * Double(seed.progression.count)
        let totalSamples = Int(totalDuration * sampleRate)

        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let pcmBuffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalSamples)) else {
            throw AudioAnalysisError.unreadableTrack
        }
        pcmBuffer.frameLength = AVAudioFrameCount(totalSamples)

        let left = pcmBuffer.floatChannelData![0]
        let right = pcmBuffer.floatChannelData![1]

        // Zero buffers.
        for i in 0..<totalSamples {
            left[i] = 0
            right[i] = 0
        }

        // Render each bar: warm electric-piano chord pad + bass note + gentle kick/shaker beat pulse.
        for (barIdx, chord) in seed.progression.enumerated() {
            let barStartSample = Int(Double(barIdx) * barDur * sampleRate)
            let barLengthSamples = min(totalSamples - barStartSample, Int(barDur * sampleRate))
            guard barLengthSamples > 0 else { continue }

            let midiNotes = chord.auditionMidiNotes()
            let bassMidi = 36 + chord.effectiveBass.rawValue
            let bassFreq = 440.0 * pow(2.0, Double(bassMidi - 69) / 12.0)

            // Chord voices with slight strum stagger & warm 2nd/3rd harmonics.
            for (voiceIdx, midi) in midiNotes.enumerated() {
                let freq = 440.0 * pow(2.0, Double(midi - 69) / 12.0)
                let stagger = Int(Double(voiceIdx) * 0.022 * sampleRate)
                let pan = Float(voiceIdx % 2 == 0 ? 0.56 : 0.44)
                let amp: Float = 0.14 / Float(max(1, midiNotes.count))

                for n in stagger..<barLengthSamples {
                    let t = Double(n - stagger) / sampleRate
                    let attack = min(1.0, t / 0.018)
                    let decay = exp(-t * 1.15)
                    let releaseStart = max(0, barDur - 0.12)
                    let release = t > releaseStart ? max(0, 1.0 - (t - releaseStart) / 0.12) : 1.0
                    let env = Float(attack * decay * release)

                    let fundamental = sin(2.0 * .pi * freq * t)
                    let harmonic2 = 0.28 * sin(2.0 * .pi * freq * 2.0 * t) * exp(-t * 2.5)
                    let harmonic3 = 0.08 * sin(2.0 * .pi * freq * 3.0 * t) * exp(-t * 4.0)
                    let sample = Float(fundamental + harmonic2 + harmonic3) * env * amp

                    let idx = barStartSample + n
                    left[idx] += sample * pan * 2.0
                    right[idx] += sample * (1.0 - pan) * 2.0
                }
            }

            // Warm bass pulse on beats 1 and 3.
            for beat in [0, 2] {
                let bStart = barStartSample + Int(Double(beat) * beatDur * sampleRate)
                let bLen = min(totalSamples - bStart, Int(beatDur * 1.85 * sampleRate))
                guard bLen > 0 else { continue }
                for n in 0..<bLen {
                    let t = Double(n) / sampleRate
                    let env = Float(min(1.0, t / 0.012) * exp(-t * 2.2))
                    let sample = Float(sin(2.0 * .pi * bassFreq * t) + 0.22 * sin(4.0 * .pi * bassFreq * t)) * env * 0.22
                    left[bStart + n] += sample
                    right[bStart + n] += sample
                }
            }

            // Subtle rhythmic pulse (kick on 1/3, soft rim on 2/4) for clear beat tracking.
            for beat in 0..<4 {
                let hitStart = barStartSample + Int(Double(beat) * beatDur * sampleRate)
                let hitLen = min(totalSamples - hitStart, Int(0.11 * sampleRate))
                guard hitLen > 0 else { continue }
                let isKick = (beat % 2 == 0)
                for n in 0..<hitLen {
                    let t = Double(n) / sampleRate
                    if isKick {
                        let sweep = 115.0 * exp(-t * 28.0) + 48.0
                        let env = Float(exp(-t * 26.0))
                        let s = Float(sin(2.0 * .pi * sweep * t)) * env * 0.20
                        left[hitStart + n] += s
                        right[hitStart + n] += s
                    } else {
                        let env = Float(exp(-t * 55.0))
                        let s = Float(sin(2.0 * .pi * 920.0 * t) * 0.5 + sin(2.0 * .pi * 1480.0 * t) * 0.5) * env * 0.07
                        left[hitStart + n] += s
                        right[hitStart + n] += s
                    }
                }
            }
        }

        // Soft limiter + waveform peaks.
        var waveform = Array(repeating: Float(0.1), count: 140)
        let bucket = max(1, totalSamples / 140)
        var maxPeak: Float = 0.001
        for i in 0..<totalSamples {
            let l = tanh(left[i])
            let r = tanh(right[i])
            left[i] = l
            right[i] = r
            let bIdx = min(139, i / bucket)
            let mag = max(abs(l), abs(r))
            if mag > waveform[bIdx] {
                waveform[bIdx] = mag
                maxPeak = max(maxPeak, mag)
            }
        }
        waveform = waveform.map { max(0.12, min(1.0, $0 / maxPeak)) }

        let safeSlug = seed.title
            .lowercased()
            .replacingOccurrences(of: " ", with: "-")
        let fileName = "demo-\(safeSlug).wav"
        let outURL = SongAudioStorage.fileURL(for: fileName)
        if FileManager.default.fileExists(atPath: outURL.path) {
            try? FileManager.default.removeItem(at: outURL)
        }

        let audioFile = try AVAudioFile(
            forWriting: outURL,
            settings: format.settings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        try audioFile.write(from: pcmBuffer)

        return (fileName, totalDuration, waveform)
    }
}
