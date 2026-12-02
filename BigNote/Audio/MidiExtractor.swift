//
//  MidiExtractor.swift
//  BigNote
//

import Accelerate
import Foundation

nonisolated struct ExtractedMidiNote: Sendable, Hashable {
    let midiPitch: Int
    let startTime: Double
    let duration: Double
    let velocity: Int
    let handRaw: Int

    init(
        midiPitch: Int,
        startTime: Double,
        duration: Double,
        velocity: Int,
        handRaw: Int = 0
    ) {
        self.midiPitch = midiPitch
        self.startTime = startTime
        self.duration = duration
        self.velocity = velocity
        self.handRaw = handRaw
    }
}

nonisolated enum MidiExtractor {
    /// Piano-grade polyphonic Audio-to-MIDI extractor using 40ms windowed FFT,
    /// parabolic frequency refinement, harmonic overtone suppression, and onset re-attack detection.
    /// Captures both sustained chords AND individual melodies, arpeggios, passing tones, and repeated strikes.
    static func extractNotes(
        samples: [Float],
        sampleRate: Double,
        maxNotes: Int = 4000
    ) -> [ExtractedMidiNote] {
        guard samples.count >= 4096, sampleRate > 0 else { return [] }

        let fftSize = 4096
        let hopSize = max(512, Int(sampleRate * 0.04)) // 40ms resolution (~25 fps)
        let log2n = vDSP_Length(log2(Double(fftSize)))
        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return [] }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        var window = Array(repeating: Float(0), count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))

        let halfN = fftSize / 2
        let binHz = sampleRate / Double(fftSize)
        let frameDur = Double(hopSize) / sampleRate

        // Pass 1: Compute per-frame pitch magnitude vectors (MIDI 33..96 = A1..C7) and global energy reference.
        let minMidi = 33
        let maxMidi = 96
        let pitchCount = maxMidi - minMidi + 1

        var frameTimes: [Double] = []
        var frameSpectra: [[Float]] = []
        var globalMaxMag: Float = 0.0001

        var offset = 0
        while offset + fftSize <= samples.count {
            // Timestamp at the Hann window center so notes align with their audible attack rather than 93ms early.
            let time = Double(offset + fftSize / 2) / sampleRate
            var frame = Array(samples[offset..<(offset + fftSize)])
            vDSP_vmul(frame, 1, window, 1, &frame, 1, vDSP_Length(fftSize))

            var real = Array(repeating: Float(0), count: halfN)
            var imag = Array(repeating: Float(0), count: halfN)
            var magsSq = Array(repeating: Float(0), count: halfN)

            real.withUnsafeMutableBufferPointer { rPtr in
                imag.withUnsafeMutableBufferPointer { iPtr in
                    var split = DSPSplitComplex(realp: rPtr.baseAddress!, imagp: iPtr.baseAddress!)
                    frame.withUnsafeBytes { raw in
                        let cPtr = raw.bindMemory(to: DSPComplex.self)
                        vDSP_ctoz(cPtr.baseAddress!, 2, &split, 1, vDSP_Length(halfN))
                    }
                    vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                    vDSP_zvmags(&split, 1, &magsSq, 1, vDSP_Length(halfN))
                }
            }

            var pitchMags = Array(repeating: Float(0), count: pitchCount)
            for bin in 3..<(halfN - 2) {
                let m = magsSq[bin]
                guard m > 1e-4, m > magsSq[bin - 1], m >= magsSq[bin + 1] else { continue }

                // Quadratic parabolic interpolation on log-magnitude for exact sub-bin frequency accuracy.
                let a = log(max(1e-6, Double(magsSq[bin - 1])))
                let b = log(max(1e-6, Double(m)))
                let c = log(max(1e-6, Double(magsSq[bin + 1])))
                let denom = a - 2.0 * b + c
                let delta = abs(denom) > 1e-6 ? max(-0.5, min(0.5, 0.5 * (a - c) / denom)) : 0.0

                let freq = (Double(bin) + delta) * binHz
                guard freq >= 53.0, freq <= 2150.0 else { continue }

                let exactMidi = 69.0 + 12.0 * log2(freq / 440.0)
                let midi = Int(exactMidi.rounded())
                guard midi >= minMidi, midi <= maxMidi else { continue }
                // Reject far off-pitch noise peaks (> 38 cents from semitone center).
                guard abs(exactMidi - Double(midi)) <= 0.38 else { continue }

                let amp = sqrt(m)
                let idx = midi - minMidi
                if amp > pitchMags[idx] {
                    pitchMags[idx] = amp
                }
                if amp > globalMaxMag {
                    globalMaxMag = amp
                }
            }

            frameTimes.append(time)
            frameSpectra.append(pitchMags)
            offset += hopSize
        }

        guard !frameSpectra.isEmpty else { return [] }

        // Pass 2: Harmonic overtone suppression + onset re-attack tracking.
        struct ActiveNote {
            let start: Double
            var peakMag: Float
            var lastMag: Float
            var minSincePeak: Float
            var silentFrames: Int
        }

        let globalNoiseFloor = max(0.35, globalMaxMag * 0.045)
        var prevRaw = Array(repeating: Float(0), count: pitchCount)
        var activeNotes: [Int: ActiveNote] = [:]
        var finished: [ExtractedMidiNote] = []

        for frameIdx in 0..<frameSpectra.count {
            let time = frameTimes[frameIdx]
            let raw = frameSpectra[frameIdx]

            // Positive spectral flux per pitch (flags freshly struck notes even at harmonic intervals!).
            var flux = Array(repeating: Float(0), count: pitchCount)
            for i in 0..<pitchCount {
                flux[i] = max(0, raw[i] - prevRaw[i] * 1.15)
            }

            // Copy raw magnitudes and suppress expected harmonic overtones of strong lower fundamentals.
            var cleaned = raw
            let framePeak = raw.max() ?? 0
            let harmonicBaseThreshold = max(globalNoiseFloor * 1.4, framePeak * 0.16)

            for i in 0..<pitchCount {
                let fundAmp = cleaned[i]
                guard fundAmp >= harmonicBaseThreshold else { continue }

                // Subtract 2nd (+12), 3rd (+19), 4th (+24), and 5th (+28) harmonic shadows unless freshly struck.
                let harmonics: [(semitones: Int, weight: Float)] = [
                    (12, 0.44),
                    (19, 0.28),
                    (24, 0.16),
                    (28, 0.10)
                ]
                for h in harmonics {
                    let hIdx = i + h.semitones
                    guard hIdx < pitchCount else { continue }
                    // Preserve genuine freshly struck octave/fifth melody notes.
                    let hasFreshOnset = flux[hIdx] > max(globalNoiseFloor, raw[hIdx] * 0.42)
                    let suppression = hasFreshOnset ? (h.weight * 0.35) : h.weight
                    cleaned[hIdx] = max(0, cleaned[hIdx] - fundAmp * suppression)
                }
            }

            // Adaptive per-frame threshold so quiet melody notes between chords are STILL captured!
            let cleanedPeak = cleaned.max() ?? 0
            let onsetThreshold = max(globalNoiseFloor * 1.35, cleanedPeak * 0.13)
            let sustainThreshold = max(globalNoiseFloor * 0.85, cleanedPeak * 0.075)

            // Pick up to 6 polyphonic voices per frame (enough for full 2-hand chords + melody).
            var candidateIndices: [Int] = []
            for i in 0..<pitchCount {
                let midi = minMidi + i
                let thresh = activeNotes[midi] != nil ? sustainThreshold : onsetThreshold
                if cleaned[i] >= thresh {
                    candidateIndices.append(i)
                }
            }
            candidateIndices.sort { cleaned[$0] > cleaned[$1] }
            let chosenSet = Set(candidateIndices.prefix(6).map { minMidi + $0 })

            // Update / close existing notes or split on re-attack!
            for (midi, var info) in activeNotes {
                let idx = midi - minMidi
                let amp = cleaned[idx]

                if chosenSet.contains(midi) {
                    // Check for fresh re-attack (same key struck repeatedly!).
                    let dippedEnough = info.minSincePeak < info.peakMag * 0.65
                    let spikedUp = amp > max(info.lastMag * 1.55, onsetThreshold * 1.15)
                    let heldLongEnough = (time - info.start) >= 0.09

                    if dippedEnough && spikedUp && heldLongEnough {
                        // Emit prior strike and start a fresh onset right now.
                        let vel = velocityFrom(mag: info.peakMag, maxMag: globalMaxMag)
                        finished.append(
                            ExtractedMidiNote(
                                midiPitch: midi,
                                startTime: info.start,
                                duration: max(0.07, time - info.start - 0.01),
                                velocity: vel
                            )
                        )
                        activeNotes[midi] = ActiveNote(
                            start: time,
                            peakMag: amp,
                            lastMag: amp,
                            minSincePeak: amp,
                            silentFrames: 0
                        )
                    } else {
                        info.peakMag = max(info.peakMag, amp)
                        info.minSincePeak = min(info.minSincePeak, amp)
                        info.lastMag = amp
                        info.silentFrames = 0
                        activeNotes[midi] = info
                    }
                } else {
                    // Allow a 1-frame grace dip (40ms) to bridge brief acoustic interference without chopping notes.
                    info.silentFrames += 1
                    info.lastMag = amp
                    info.minSincePeak = min(info.minSincePeak, amp)
                    if info.silentFrames >= 2 {
                        let dur = (time - frameDur) - info.start
                        if dur >= 0.065 {
                            let vel = velocityFrom(mag: info.peakMag, maxMag: globalMaxMag)
                            finished.append(
                                ExtractedMidiNote(
                                    midiPitch: midi,
                                    startTime: info.start,
                                    duration: dur,
                                    velocity: vel
                                )
                            )
                        }
                        activeNotes.removeValue(forKey: midi)
                    } else {
                        activeNotes[midi] = info
                    }
                }
            }

            // Open brand-new notes.
            for midi in chosenSet where activeNotes[midi] == nil {
                let amp = cleaned[midi - minMidi]
                activeNotes[midi] = ActiveNote(
                    start: time,
                    peakMag: amp,
                    lastMag: amp,
                    minSincePeak: amp,
                    silentFrames: 0
                )
            }

            prevRaw = raw
        }

        // Flush remaining active notes at end of recording.
        let endTime = Double(samples.count) / sampleRate
        for (midi, info) in activeNotes {
            let dur = max(frameDur, endTime - info.start)
            if dur >= 0.065 {
                let vel = velocityFrom(mag: info.peakMag, maxMag: globalMaxMag)
                finished.append(
                    ExtractedMidiNote(
                        midiPitch: midi,
                        startTime: info.start,
                        duration: dur,
                        velocity: vel
                    )
                )
            }
        }

        return Array(
            finished
                .sorted {
                    if abs($0.startTime - $1.startTime) > 0.015 { return $0.startTime < $1.startTime }
                    return $0.midiPitch < $1.midiPitch
                }
                .prefix(maxNotes)
        )
    }

    private static func velocityFrom(mag: Float, maxMag: Float) -> Int {
        let ratio = max(0, min(1, mag / max(0.001, maxMag)))
        let curved = pow(ratio, 0.55)
        return max(48, min(124, Int((48.0 + curved * 76.0).rounded())))
    }
}
