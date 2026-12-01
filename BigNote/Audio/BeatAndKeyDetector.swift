//
//  BeatAndKeyDetector.swift
//  BigNote
//

import Accelerate
import Foundation

nonisolated struct DetectedBeat: Sendable {
    let timestamp: Double
    let barIndex: Int
    let beatInBar: Int
    let isDownbeat: Bool
}

nonisolated struct BeatAndKeyAnalysis: Sendable {
    let bpm: Double
    let timeSignatureNumerator: Int
    let beats: [DetectedBeat]
    let keyRoot: PitchClass
    let keyIsMinor: Bool
}

nonisolated enum BeatAndKeyDetector {
    // Krumhansl-Schmuckler tonal key profiles (C major & C minor).
    private static let majorProfile: [Float] = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
    private static let minorProfile: [Float] = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]

    /// Estimates BPM, bar/beat grid, and musical key from mono PCM audio + average chromagram.
    static func analyze(
        samples: [Float],
        sampleRate: Double,
        averageChroma: [Float]
    ) -> BeatAndKeyAnalysis {
        let duration = sampleRate > 0 ? Double(samples.count) / sampleRate : 0
        let (bpm, firstBeatOffset) = estimateTempoAndPhase(samples: samples, sampleRate: sampleRate)
        let beatsPerBar = 4
        let beatPeriod = 60.0 / max(50.0, bpm)

        var beats: [DetectedBeat] = []
        if duration > 0.25 {
            var t = firstBeatOffset
            var beatCounter = 0
            while t < duration - 0.05 {
                let barIdx = (beatCounter / beatsPerBar) + 1
                let beatInBar = (beatCounter % beatsPerBar) + 1
                beats.append(
                    DetectedBeat(
                        timestamp: t,
                        barIndex: barIdx,
                        beatInBar: beatInBar,
                        isDownbeat: beatInBar == 1
                    )
                )
                beatCounter += 1
                t += beatPeriod
            }
        }

        let (keyRoot, keyIsMinor) = detectKey(from: averageChroma)

        return BeatAndKeyAnalysis(
            bpm: bpm,
            timeSignatureNumerator: beatsPerBar,
            beats: beats,
            keyRoot: keyRoot,
            keyIsMinor: keyIsMinor
        )
    }

    /// Estimates musical key from a 12-bin chromagram via Krumhansl-Schmuckler correlation.
    static func detectKey(from chroma: [Float]) -> (PitchClass, Bool) {
        guard chroma.count == 12 else { return (.c, false) }

        var bestScore: Float = -Float.infinity
        var bestRoot: PitchClass = .c
        var bestMinor = false

        for root in PitchClass.allCases {
            let majCorr = pearsonCorrelation(chroma: chroma, profile: majorProfile, shift: root.rawValue)
            if majCorr > bestScore {
                bestScore = majCorr
                bestRoot = root
                bestMinor = false
            }

            let minCorr = pearsonCorrelation(chroma: chroma, profile: minorProfile, shift: root.rawValue)
            if minCorr > bestScore {
                bestScore = minCorr
                bestRoot = root
                bestMinor = true
            }
        }

        return (bestRoot, bestMinor)
    }

    // MARK: - Tempo & Phase Tracking

    private static func estimateTempoAndPhase(samples: [Float], sampleRate: Double) -> (Double, Double) {
        guard samples.count > 4096, sampleRate > 0 else { return (120.0, 0.0) }

        // Build onset strength envelope (~86 Hz frame rate at 44.1kHz).
        let hopSize = max(256, Int(sampleRate / 86.0))
        let frameCount = max(0, (samples.count - hopSize) / hopSize)
        guard frameCount > 64 else { return (120.0, 0.0) }

        let envRate = sampleRate / Double(hopSize)
        var energies = Array(repeating: Float(0), count: frameCount)

        for i in 0..<frameCount {
            let start = i * hopSize
            var ms: Float = 0
            samples.withUnsafeBufferPointer { ptr in
                vDSP_measqv(ptr.baseAddress! + start, 1, &ms, vDSP_Length(hopSize))
            }
            energies[i] = log1p(sqrt(ms) * 40.0)
        }

        // Half-wave rectified first difference = onset flux.
        var onset = Array(repeating: Float(0), count: frameCount)
        for i in 1..<frameCount {
            onset[i] = max(0, energies[i] - energies[i - 1])
        }

        // Autocorrelate lags corresponding to 68...172 BPM.
        let minLag = max(4, Int((60.0 / 172.0) * envRate))
        let maxLag = min(frameCount / 2, Int((60.0 / 68.0) * envRate))
        guard maxLag > minLag else { return (120.0, 0.0) }

        var bestLag = Int((60.0 / 120.0) * envRate)
        var bestCorr: Float = -1

        for lag in minLag...maxLag {
            let count = frameCount - lag
            var dot: Float = 0
            onset.withUnsafeBufferPointer { ptr in
                vDSP_dotpr(ptr.baseAddress!, 1, ptr.baseAddress! + lag, 1, &dot, vDSP_Length(count))
            }
            let bpmCandidate = 60.0 * envRate / Double(lag)
            // Mild Gaussian prior centered at 112 BPM reduces half/double-time octave errors.
            let octavePrior = Float(exp(-pow((bpmCandidate - 112.0) / 48.0, 2.0)))
            let score = (dot / Float(count)) * (0.72 + 0.28 * octavePrior)

            if score > bestCorr {
                bestCorr = score
                bestLag = lag
            }
        }

        let estimatedBPM = (60.0 * envRate / Double(bestLag)).rounded()
        let clampedBPM = min(180.0, max(60.0, estimatedBPM))

        // Estimate downbeat phase offset by summing onset energy modulo bestLag.
        var bestPhase = 0
        var bestPhaseEnergy: Float = -1
        for phase in 0..<bestLag {
            var sum: Float = 0
            var idx = phase
            while idx < frameCount {
                sum += onset[idx]
                idx += bestLag
            }
            if sum > bestPhaseEnergy {
                bestPhaseEnergy = sum
                bestPhase = phase
            }
        }

        let firstOffset = Double(bestPhase) / envRate
        return (clampedBPM, firstOffset)
    }

    private static func pearsonCorrelation(chroma: [Float], profile: [Float], shift: Int) -> Float {
        var rotated = Array(repeating: Float(0), count: 12)
        for i in 0..<12 {
            rotated[(i + shift) % 12] = profile[i]
        }

        let meanC = chroma.reduce(0, +) / 12.0
        let meanP = rotated.reduce(0, +) / 12.0

        var num: Float = 0
        var denC: Float = 0
        var denP: Float = 0
        for i in 0..<12 {
            let dc = chroma[i] - meanC
            let dp = rotated[i] - meanP
            num += dc * dp
            denC += dc * dc
            denP += dp * dp
        }

        let denom = sqrt(denC * denP)
        return denom > 1e-6 ? num / denom : 0
    }
}
