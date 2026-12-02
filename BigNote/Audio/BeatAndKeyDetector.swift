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

    /// Estimates BPM, DP-tracked bar/beat grid, and musical key from mono PCM audio + average chromagram.
    static func analyze(
        samples: [Float],
        sampleRate: Double,
        averageChroma: [Float]
    ) -> BeatAndKeyAnalysis {
        let (bpm, beats) = trackTempoAndBeats(samples: samples, sampleRate: sampleRate)
        let (keyRoot, keyIsMinor) = detectKey(from: averageChroma)

        return BeatAndKeyAnalysis(
            bpm: bpm,
            timeSignatureNumerator: 4,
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

    // MARK: - Dynamic-Programming Beat & Tempo Tracking

    /// Tracks real beat onsets across the song via parabolic-refined autocorrelation + Ellis (2007)
    /// dynamic programming so live tempo drift, non-integer BPMs, and leading silence never cause drift.
    private static func trackTempoAndBeats(samples: [Float], sampleRate: Double) -> (Double, [DetectedBeat]) {
        guard samples.count > 4096, sampleRate > 0 else { return (120.0, []) }
        let duration = Double(samples.count) / sampleRate
        guard duration > 0.25 else { return (120.0, []) }

        // 1) Build ~100 Hz adaptive onset strength envelope (10ms resolution).
        let hopSize = max(128, Int((sampleRate / 100.0).rounded()))
        let frameCount = max(0, (samples.count - hopSize) / hopSize)
        guard frameCount > 64 else {
            return (120.0, regularFallbackBeats(bpm: 120.0, startTime: 0, duration: duration))
        }

        let envRate = sampleRate / Double(hopSize)
        var energies = Array(repeating: Float(0), count: frameCount)
        var maxEnergy: Float = 0

        for i in 0..<frameCount {
            let start = i * hopSize
            var ms: Float = 0
            samples.withUnsafeBufferPointer { ptr in
                vDSP_measqv(ptr.baseAddress! + start, 1, &ms, vDSP_Length(hopSize))
            }
            let e = log1p(sqrt(ms) * 60.0)
            energies[i] = e
            if e > maxEnergy { maxEnergy = e }
        }

        guard maxEnergy > 0.02 else {
            return (120.0, regularFallbackBeats(bpm: 120.0, startTime: 0, duration: duration))
        }

        // Half-wave rectified first difference = onset flux.
        var onset = Array(repeating: Float(0), count: frameCount)
        for i in 1..<frameCount {
            onset[i] = max(0, energies[i] - energies[i - 1])
        }

        // Subtract local mean so steady pads don't blur rhythmic transients.
        let localHalfWin = max(4, Int(0.12 * envRate))
        var prefixSum = Array(repeating: Float(0), count: frameCount + 1)
        for i in 0..<frameCount {
            prefixSum[i + 1] = prefixSum[i] + onset[i]
        }

        var cleanOnset = Array(repeating: Float(0), count: frameCount)
        var maxClean: Float = 1e-6
        for i in 0..<frameCount {
            let lo = max(0, i - localHalfWin)
            let hi = min(frameCount, i + localHalfWin + 1)
            let mean = (prefixSum[hi] - prefixSum[lo]) / Float(max(1, hi - lo))
            let val = max(0, onset[i] - mean * 0.85)
            cleanOnset[i] = val
            if val > maxClean { maxClean = val }
        }

        let silenceThreshold = maxEnergy * 0.08
        let firstSoundFrame = energies.firstIndex(where: { $0 >= silenceThreshold }) ?? 0
        let lastSoundFrame = energies.lastIndex(where: { $0 >= silenceThreshold }) ?? (frameCount - 1)
        let firstSoundTime = Double(firstSoundFrame * hopSize) / sampleRate

        guard maxClean > 1e-4, lastSoundFrame > firstSoundFrame + 20 else {
            return (120.0, regularFallbackBeats(bpm: 120.0, startTime: firstSoundTime, duration: duration))
        }

        var invMax = 1.0 / maxClean
        vDSP_vsmul(cleanOnset, 1, &invMax, &cleanOnset, 1, vDSP_Length(frameCount))

        // 2) Autocorrelate lags for 62...176 BPM with parabolic sub-lag interpolation.
        let minLag = max(8, Int(floor((60.0 / 176.0) * envRate)))
        let maxLag = min(frameCount / 2, Int(ceil((60.0 / 62.0) * envRate)))
        guard maxLag > minLag + 2 else {
            return (120.0, regularFallbackBeats(bpm: 120.0, startTime: firstSoundTime, duration: duration))
        }

        var rawCorr = Array(repeating: Float(0), count: maxLag + 1)
        for lag in minLag...maxLag {
            let count = frameCount - lag
            var dot: Float = 0
            cleanOnset.withUnsafeBufferPointer { ptr in
                vDSP_dotpr(ptr.baseAddress!, 1, ptr.baseAddress! + lag, 1, &dot, vDSP_Length(count))
            }
            rawCorr[lag] = dot / Float(count)
        }

        var bestLag = Int((60.0 / 120.0) * envRate)
        var bestScore: Float = -1
        for lag in minLag...maxLag {
            let bpmCandidate = 60.0 * envRate / Double(lag)
            // Mild Gaussian prior centered at 114 BPM reduces half/double-time octave errors.
            let octavePrior = Float(exp(-pow((bpmCandidate - 114.0) / 48.0, 2.0)))
            let doubleLagBonus: Float = (lag * 2 <= maxLag) ? rawCorr[lag * 2] * 0.25 : 0
            let score = (rawCorr[lag] + doubleLagBonus) * (0.74 + 0.26 * octavePrior)
            if score > bestScore {
                bestScore = score
                bestLag = lag
            }
        }

        var exactLag = Double(bestLag)
        if bestLag > minLag && bestLag < maxLag {
            let a = Double(rawCorr[bestLag - 1])
            let b = Double(rawCorr[bestLag])
            let c = Double(rawCorr[bestLag + 1])
            let denom = a - 2.0 * b + c
            if abs(denom) > 1e-9 && b >= a && b >= c {
                let delta = max(-0.5, min(0.5, 0.5 * (a - c) / denom))
                exactLag = Double(bestLag) + delta
            }
        }

        let exactBPM = min(180.0, max(60.0, 60.0 * envRate / exactLag))
        let beatPeriodFrames = exactLag

        // 3) Mild Gaussian smoothing (~15ms sigma) so DP locks cleanly to true beat peaks.
        var smoothed = Array(repeating: Float(0), count: frameCount)
        let kernel: [Float] = [0.06, 0.24, 0.40, 0.24, 0.06]
        for i in 0..<frameCount {
            var acc: Float = 0
            for k in -2...2 {
                let idx = i + k
                if idx >= 0 && idx < frameCount {
                    acc += cleanOnset[idx] * kernel[k + 2]
                }
            }
            smoothed[i] = acc
        }

        // 4) Dynamic Programming beat tracking across audible region.
        let tightness: Float = 6.5
        let minStep = max(4, Int((beatPeriodFrames * 0.55).rounded()))
        let maxStep = max(minStep + 1, Int((beatPeriodFrames * 1.65).rounded()))

        var penaltyTable = Array(repeating: Float(0), count: maxStep + 1)
        for step in minStep...maxStep {
            let ratio = log(Double(step) / beatPeriodFrames)
            penaltyTable[step] = tightness * Float(ratio * ratio)
        }

        var dpScore = Array(repeating: Float(0), count: frameCount)
        var backPtr = Array(repeating: -1, count: frameCount)

        for t in firstSoundFrame...lastSoundFrame {
            let localO = smoothed[t]
            var bestPrevScore: Float = 0
            var bestPrev = -1

            let lo = max(firstSoundFrame, t - maxStep)
            let hi = t - minStep
            if hi >= lo {
                bestPrevScore = -Float.infinity
                for prev in lo...hi {
                    let candidate = dpScore[prev] - penaltyTable[t - prev]
                    if candidate > bestPrevScore {
                        bestPrevScore = candidate
                        bestPrev = prev
                    }
                }
                if bestPrevScore < 0 {
                    bestPrevScore = 0
                    bestPrev = -1
                }
            }

            dpScore[t] = localO + bestPrevScore
            backPtr[t] = bestPrev
        }

        let endSearchLo = max(firstSoundFrame, lastSoundFrame - Int(beatPeriodFrames * 2.0))
        var endBeat = lastSoundFrame
        var bestEndScore: Float = -Float.infinity
        for t in endSearchLo...lastSoundFrame {
            if dpScore[t] > bestEndScore {
                bestEndScore = dpScore[t]
                endBeat = t
            }
        }

        var beatFrames: [Int] = []
        var cursor = endBeat
        while cursor >= firstSoundFrame {
            beatFrames.append(cursor)
            let next = backPtr[cursor]
            if next < firstSoundFrame || next >= cursor { break }
            cursor = next
        }
        beatFrames.reverse()

        // Fill any missing opening beat right after firstSoundFrame if DP latched onto beat 2.
        while let first = beatFrames.first, Double(first - firstSoundFrame) >= beatPeriodFrames * 0.85 {
            let candidateCenter = Int((Double(first) - beatPeriodFrames).rounded())
            let searchLo = max(firstSoundFrame, candidateCenter - 3)
            let searchHi = min(first - minStep, candidateCenter + 3)
            guard searchHi >= searchLo else { break }
            var bestF = candidateCenter
            var bestV: Float = -1
            for f in searchLo...searchHi {
                if cleanOnset[f] > bestV {
                    bestV = cleanOnset[f]
                    bestF = f
                }
            }
            beatFrames.insert(bestF, at: 0)
        }

        guard beatFrames.count >= 2 else {
            let roundedBPM = (exactBPM * 10.0).rounded() / 10.0
            return (roundedBPM, regularFallbackBeats(bpm: roundedBPM, startTime: firstSoundTime, duration: duration))
        }

        // Convert frames to centered timestamps (zero frame-edge bias).
        let beatTimes = beatFrames.map { (Double($0) + 0.5) * Double(hopSize) / sampleRate }

        // 5) Refine reported BPM from 4-beat bar spans (eliminates single-frame quantization noise).
        var refinedBPM = exactBPM
        if beatTimes.count >= 8 {
            var fourBeatPeriods: [Double] = []
            for i in 0..<(beatTimes.count - 4) {
                let perBeat = (beatTimes[i + 4] - beatTimes[i]) / 4.0
                if perBeat > 0.28 && perBeat < 1.15 {
                    fourBeatPeriods.append(perBeat)
                }
            }
            if !fourBeatPeriods.isEmpty {
                fourBeatPeriods.sort()
                let medianPeriod = fourBeatPeriods[fourBeatPeriods.count / 2]
                refinedBPM = min(180.0, max(60.0, 60.0 / medianPeriod))
            }
        }
        let cleanBPM = (refinedBPM * 10.0).rounded() / 10.0

        // 6) Estimate downbeat phase (0..3) from accented onset + energy modulo 4 beats.
        let beatsPerBar = 4
        var phaseScores = Array(repeating: Float(0), count: beatsPerBar)
        for (idx, frame) in beatFrames.enumerated() {
            let energyAfter = energies[min(frameCount - 1, frame + 1)]
            phaseScores[idx % beatsPerBar] += cleanOnset[frame] * 1.4 + energyAfter * 0.35
        }
        let bestDownbeatPhase = phaseScores.enumerated().max(by: { $0.element < $1.element })?.offset ?? 0

        var beats: [DetectedBeat] = []
        beats.reserveCapacity(beatTimes.count)
        for (idx, time) in beatTimes.enumerated() {
            let shifted = idx - bestDownbeatPhase
            let barIdx: Int
            let beatInBar: Int
            if shifted >= 0 {
                barIdx = (shifted / beatsPerBar) + 1
                beatInBar = (shifted % beatsPerBar) + 1
            } else {
                barIdx = 1
                beatInBar = ((shifted % beatsPerBar) + beatsPerBar) % beatsPerBar + 1
            }
            beats.append(
                DetectedBeat(
                    timestamp: max(0, min(duration, time)),
                    barIndex: barIdx,
                    beatInBar: beatInBar,
                    isDownbeat: beatInBar == 1
                )
            )
        }

        return (cleanBPM, beats)
    }

    private static func regularFallbackBeats(bpm: Double, startTime: Double, duration: Double) -> [DetectedBeat] {
        let beatsPerBar = 4
        let beatPeriod = 60.0 / max(50.0, bpm)
        var beats: [DetectedBeat] = []
        var t = max(0, startTime)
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
        return beats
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
