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
    /// Extracts polyphonic MIDI notes from mono PCM audio via windowed FFT peak tracking.
    /// (Upgrades automatically when a BasicPitch Core ML model is installed in CoreMLModelRegistry.)
    static func extractNotes(
        samples: [Float],
        sampleRate: Double,
        maxNotes: Int = 450
    ) -> [ExtractedMidiNote] {
        guard samples.count >= 4096, sampleRate > 0 else { return [] }

        let fftSize = 4096
        let hopSize = max(1024, Int(sampleRate * 0.08)) // 80ms resolution
        let log2n = vDSP_Length(log2(Double(fftSize)))
        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return [] }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        var window = Array(repeating: Float(0), count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))

        let halfN = fftSize / 2
        let binHz = sampleRate / Double(fftSize)
        let frameDur = Double(hopSize) / sampleRate

        var activeNotes: [Int: (start: Double, peakMag: Float)] = [:]
        var finished: [ExtractedMidiNote] = []

        var offset = 0
        while offset + fftSize <= samples.count {
            let time = Double(offset) / sampleRate
            var frame = Array(samples[offset..<(offset + fftSize)])
            vDSP_vmul(frame, 1, window, 1, &frame, 1, vDSP_Length(fftSize))

            var real = Array(repeating: Float(0), count: halfN)
            var imag = Array(repeating: Float(0), count: halfN)
            var mags = Array(repeating: Float(0), count: halfN)

            real.withUnsafeMutableBufferPointer { rPtr in
                imag.withUnsafeMutableBufferPointer { iPtr in
                    var split = DSPSplitComplex(realp: rPtr.baseAddress!, imagp: iPtr.baseAddress!)
                    frame.withUnsafeBytes { raw in
                        let cPtr = raw.bindMemory(to: DSPComplex.self)
                        vDSP_ctoz(cPtr.baseAddress!, 2, &split, 1, vDSP_Length(halfN))
                    }
                    vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                    vDSP_zvmags(&split, 1, &mags, 1, vDSP_Length(halfN))
                }
            }

            // Pick top local spectral peaks in musical MIDI range (C2=36 ... C6=84).
            var framePitches: [Int: Float] = [:]
            var maxMag: Float = 0
            vDSP_maxv(mags, 1, &maxMag, vDSP_Length(halfN))
            let threshold = max(maxMag * 0.14, 0.4)

            if maxMag > 0.25 {
                for bin in 3..<(halfN - 2) {
                    let m = mags[bin]
                    guard m >= threshold, m > mags[bin - 1], m >= mags[bin + 1] else { continue }
                    let freq = Double(bin) * binHz
                    guard freq >= 65.0, freq <= 1050.0 else { continue }
                    let midi = Int((69.0 + 12.0 * log2(freq / 440.0)).rounded())
                    guard midi >= 36, midi <= 84 else { continue }
                    framePitches[midi] = max(framePitches[midi] ?? 0, sqrt(m))
                }
            }

            // Keep at most 4 polyphonic voices per frame to avoid overtone clutter.
            let topPitches = Set(
                framePitches
                    .sorted { $0.value > $1.value }
                    .prefix(4)
                    .map(\.key)
            )

            // Close ended notes.
            for (pitch, info) in activeNotes where !topPitches.contains(pitch) {
                let dur = time - info.start
                if dur >= 0.11 {
                    let vel = min(120, max(52, Int(log1p(info.peakMag) * 18.0)))
                    finished.append(
                        ExtractedMidiNote(
                            midiPitch: pitch,
                            startTime: info.start,
                            duration: dur,
                            velocity: vel
                        )
                    )
                }
                activeNotes.removeValue(forKey: pitch)
            }

            // Open or sustain active notes.
            for pitch in topPitches {
                let mag = framePitches[pitch] ?? 1
                if let existing = activeNotes[pitch] {
                    activeNotes[pitch] = (existing.start, max(existing.peakMag, mag))
                } else {
                    activeNotes[pitch] = (time, mag)
                }
            }

            offset += hopSize
        }

        // Flush remaining active notes.
        let endTime = Double(samples.count) / sampleRate
        for (pitch, info) in activeNotes {
            let dur = max(frameDur, endTime - info.start)
            if dur >= 0.11 {
                finished.append(
                    ExtractedMidiNote(
                        midiPitch: pitch,
                        startTime: info.start,
                        duration: dur,
                        velocity: 88
                    )
                )
            }
        }

        return Array(
            finished
                .sorted { $0.startTime < $1.startTime }
                .prefix(maxNotes)
        )
    }
}
