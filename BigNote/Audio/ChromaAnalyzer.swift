//
//  ChromaAnalyzer.swift
//  BigNote
//

import Accelerate
import Foundation

nonisolated struct ChromaFrameResult: Sendable {
    let chroma: [Float]
    let peakNormalizedChroma: [Float]
    let bassPitchClass: PitchClass?
    let bassMidiNote: Int?
    let bassStrength: Float
    let activeMidiNotes: [Int]
    let rmsEnergy: Float
    var spectralFlatness: Float = 0
}

nonisolated struct ChordEstimate: Sendable, Hashable {
    let symbol: ChordSymbol?
    let bassPitchClass: PitchClass?
    let bassMidiNote: Int?
    let activeMidiNotes: [Int]
    let confidence: Double
    let chroma: [Float]
}

nonisolated enum ChromaAnalyzer {
    /// Extracts a harmonic-compensated 12-bin chromagram, high-res left-hand bass note,
    /// and polyphonic MIDI peaks from mono PCM samples.
    static func analyzeFrame(
        samples: [Float],
        sampleRate: Double,
        fftSize: Int = 8192
    ) -> ChromaFrameResult {
        guard samples.count >= 512, sampleRate > 0 else {
            return emptyFrame
        }

        // Window actual input samples, remove DC offset before RMS + FFT so mic bias / sub-sonic drift
        // never inflates RMS or blinds peak picking, then zero-pad to fftSize (8192) for crisp low-end resolution.
        let n = max(4096, fftSize)
        let log2n = vDSP_Length(log2(Double(n)))
        let inputLen = min(samples.count, n)
        var windowedInput = Array(samples.prefix(inputLen))

        var meanVal: Float = 0
        vDSP_meanv(windowedInput, 1, &meanVal, vDSP_Length(inputLen))
        var negMean = -meanVal
        vDSP_vsadd(windowedInput, 1, &negMean, &windowedInput, 1, vDSP_Length(inputLen))

        // Compute AC RMS energy after DC removal.
        var meanSquare: Float = 0
        vDSP_measqv(windowedInput, 1, &meanSquare, vDSP_Length(inputLen))
        let rms = sqrt(meanSquare)
        if rms < 0.00035 {
            return ChromaFrameResult(
                chroma: Array(repeating: 0, count: 12),
                peakNormalizedChroma: Array(repeating: 0, count: 12),
                bassPitchClass: nil,
                bassMidiNote: nil,
                bassStrength: 0,
                activeMidiNotes: [],
                rmsEnergy: rms
            )
        }

        var window = Array(repeating: Float(0), count: inputLen)
        vDSP_hann_window(&window, vDSP_Length(inputLen), Int32(vDSP_HANN_NORM))
        vDSP_vmul(windowedInput, 1, window, 1, &windowedInput, 1, vDSP_Length(inputLen))

        var buffer = Array(repeating: Float(0), count: n)
        for i in 0..<inputLen {
            buffer[i] = windowedInput[i]
        }

        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            return emptyFrame
        }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        let halfN = n / 2
        var real = Array(repeating: Float(0), count: halfN)
        var imag = Array(repeating: Float(0), count: halfN)
        var magSq = Array(repeating: Float(0), count: halfN)

        real.withUnsafeMutableBufferPointer { realPtr in
            imag.withUnsafeMutableBufferPointer { imagPtr in
                var split = DSPSplitComplex(realp: realPtr.baseAddress!, imagp: imagPtr.baseAddress!)
                buffer.withUnsafeBytes { rawBytes in
                    let complexPtr = rawBytes.bindMemory(to: DSPComplex.self)
                    vDSP_ctoz(complexPtr.baseAddress!, 2, &split, 1, vDSP_Length(halfN))
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magSq, 1, vDSP_Length(halfN))
            }
        }

        var mags = Array(repeating: Float(0), count: halfN)
        var count32 = Int32(halfN)
        vvsqrtf(&mags, magSq, &count32)

        let binHz = sampleRate / Double(n)
        let minBin = max(2, Int(ceil(42.0 / binHz)))
        let maxBin = min(halfN - 3, Int(floor(2200.0 / binHz)))
        guard minBin < maxBin else { return emptyFrame }

        // Compute maxMag and Wiener spectral flatness strictly inside the musical pitch band (42 Hz – 2200 Hz)
        // so DC offset, sub-40Hz room rumble, and >2.2kHz cymbal hiss never drown out musical peaks,
        // and broadband non-tonal room noise is cleanly rejected even at sensitive RMS thresholds.
        let bandCount = maxBin - minBin + 1
        var maxMag: Float = 0
        var arithMean: Float = 0
        mags.withUnsafeBufferPointer { ptr in
            let base = ptr.baseAddress! + minBin
            vDSP_maxv(base, 1, &maxMag, vDSP_Length(bandCount))
            vDSP_meanv(base, 1, &arithMean, vDSP_Length(bandCount))
        }
        guard maxMag > 1e-5, arithMean > 1e-7 else { return emptyFrame }

        var logSum: Double = 0
        for bin in minBin...maxBin {
            logSum += log(Double(max(mags[bin], 1e-9)))
        }
        let geoMean = Float(exp(logSum / Double(bandCount)))
        let spectralFlatness = min(1.0, max(0.0, geoMean / arithMean))

        var rawChroma = Array(repeating: Float(0), count: 12)
        var midiStrengths: [Int: Float] = [:]

        // Extract local spectral peaks only (dramatically cuts broadband noise & spectral leakage).
        let peakFloor = maxMag * 0.032
        for bin in minBin...maxBin {
            let m = mags[bin]
            guard m >= peakFloor, m >= mags[bin - 1], m >= mags[bin + 1] else { continue }

            // Parabolic interpolation for sub-bin pitch accuracy.
            let alpha = mags[bin - 1]
            let beta = m
            let gamma = mags[bin + 1]
            let denom = alpha - 2 * beta + gamma
            let delta = abs(denom) > 1e-6 ? 0.5 * (alpha - gamma) / denom : 0
            let exactBin = Double(bin) + Double(max(-0.5, min(0.5, delta)))
            let freq = exactBin * binHz

            if freq < 42.0 { continue }
            if freq > 2200.0 { break }

            let midiFloat = 69.0 + 12.0 * log2(freq / 440.0)
            let nearestMidi = Int(midiFloat.rounded())
            let dist = abs(midiFloat - Double(nearestMidi))
            guard dist < 0.42 else { continue }

            let pc = ((nearestMidi % 12) + 12) % 12
            let tuningWeight = Float(exp(-dist * dist * 16.0))

            // Gentle root compression (pow 0.72) keeps fundamentals dominant over weak 3rd harmonics,
            // unlike aggressive log1p which inflated overtones into phantom 9th chords.
            let normAmp = powf(m / maxMag, 0.72) * tuningWeight

            // Weight musical chord register (C2–C6) highest; gently taper high harmonics above 1100 Hz.
            let registerWeight: Float
            if freq < 95.0 {
                registerWeight = 0.95
            } else if freq <= 900.0 {
                registerWeight = 1.2
            } else if freq <= 1400.0 {
                registerWeight = 0.55
            } else {
                registerWeight = 0.28
            }

            rawChroma[pc] += normAmp * registerWeight

            if nearestMidi >= 28 && nearestMidi <= 84 {
                midiStrengths[nearestMidi] = max(midiStrengths[nearestMidi] ?? 0, normAmp)
            }
        }

        // Subtract expected 3rd-harmonic bleed: a strong pitch class `p` produces its 3rd harmonic at `(p + 7) % 12`.
        // Example: G (7) bleeds 3rd harmonic into D (2), which previously fooled C-E-G into C9.
        var chroma = Array(repeating: Float(0), count: 12)
        for pc in 0..<12 {
            let fifthBelow = (pc + 5) % 12
            let harmonicBleed = rawChroma[fifthBelow] * 0.26
            chroma[pc] = max(0, rawChroma[pc] - harmonicBleed)
        }

        // Peak-normalized chroma (strongest pitch class = 1.0) for defining-tone gating.
        var maxChroma: Float = 0
        vDSP_maxv(chroma, 1, &maxChroma, 12)
        let peakNormalized: [Float] = maxChroma > 1e-5
            ? chroma.map { $0 / maxChroma }
            : Array(repeating: 0, count: 12)

        // L2-normalized chroma for template similarity.
        var normSq: Float = 0
        vDSP_svesq(chroma, 1, &normSq, 12)
        let norm = sqrt(normSq)
        var l2Chroma = chroma
        if norm > 1e-5 {
            var inv = 1.0 / norm
            vDSP_vsmul(chroma, 1, &inv, &l2Chroma, 1, 12)
        }

        // Detect lowest prominent fundamental pitch (Left-Hand / Bass note: E1=28 through B3=59).
        let (bassMidi, bassStrength) = detectLowestBassNote(midiStrengths: midiStrengths)
        let bassPC = bassMidi.map(PitchClass.from(midiNote:))

        // Extract top sounding MIDI notes for live piano roll visualization (filter octaves weakly below fundamental).
        let activeNotes = extractActiveMidiNotes(midiStrengths: midiStrengths, bassMidi: bassMidi)

        return ChromaFrameResult(
            chroma: l2Chroma,
            peakNormalizedChroma: peakNormalized,
            bassPitchClass: bassPC,
            bassMidiNote: bassMidi,
            bassStrength: bassStrength,
            activeMidiNotes: activeNotes,
            rmsEnergy: rms,
            spectralFlatness: spectralFlatness
        )
    }

    /// Matches a chromagram against weighted chord templates with strict defining-tone gating
    /// and accurate left-hand / slash-bass detection (e.g., C/E, C/G, Bb9/F).
    static func matchChord(
        frame: ChromaFrameResult,
        extendedVocabulary: Bool = true
    ) -> ChordEstimate {
        guard frame.rmsEnergy >= 0.0004, frame.spectralFlatness <= 0.56 else {
            return ChordEstimate(
                symbol: nil,
                bassPitchClass: nil,
                bassMidiNote: nil,
                activeMidiNotes: [],
                confidence: 0,
                chroma: frame.chroma
            )
        }

        let peak = frame.peakNormalizedChroma
        let activePCs = (0..<12).filter { peak[$0] >= 0.22 }
        guard !activePCs.isEmpty else {
            return ChordEstimate(
                symbol: nil,
                bassPitchClass: frame.bassPitchClass,
                bassMidiNote: frame.bassMidiNote,
                activeMidiNotes: frame.activeMidiNotes,
                confidence: 0,
                chroma: frame.chroma
            )
        }

        // Tonality guard: reject flat broadband room hiss / percussion bursts where energy spreads
        // evenly across all 12 pitch classes, while easily passing 2–5 note chords + melody tones.
        let sortedSq = frame.chroma.map { $0 * $0 }.sorted(by: >)
        let top5Energy = sortedSq.prefix(5).reduce(0, +)
        guard top5Energy >= 0.62 else {
            return ChordEstimate(
                symbol: nil,
                bassPitchClass: frame.bassPitchClass,
                bassMidiNote: frame.bassMidiNote,
                activeMidiNotes: frame.activeMidiNotes,
                confidence: 0,
                chroma: frame.chroma
            )
        }

        let qualities = extendedVocabulary ? ChordQuality.extendedDetectionSet : ChordQuality.basicDetectionSet
        var bestRoot: PitchClass = .c
        var bestQuality: ChordQuality = .major
        var bestScore: Float = -Float.infinity
        var secondScore: Float = -Float.infinity

        for root in PitchClass.allCases {
            // Root must have real acoustic presence, while tolerating a louder lead vocal / melody note.
            let rootEnergy = peak[root.rawValue]
            guard rootEnergy >= 0.15 else { continue }

            for quality in qualities {
                // Hard gate: defining intervals of extended/altered qualities must actually be sounding.
                guard passesDefiningToneGate(root: root, quality: quality, peak: peak) else {
                    continue
                }

                var template = Array(repeating: Float(0), count: 12)
                var chordPCSet = Set<Int>()
                for (idx, interval) in quality.intervals.enumerated() {
                    let pc = root.transposed(by: interval).rawValue
                    chordPCSet.insert(pc)
                    let w: Float = idx == 0 ? 1.25 : (idx <= 2 ? 1.0 : 0.85)
                    template[pc] = max(template[pc], w)
                }

                var tSq: Float = 0
                vDSP_svesq(template, 1, &tSq, 12)
                let tNorm = sqrt(tSq)
                guard tNorm > 1e-5 else { continue }

                var dot: Float = 0
                vDSP_dotpr(frame.chroma, 1, template, 1, &dot, 12)
                let cosine = dot / tNorm

                // Penalty for chord tones that are missing from the actual audio.
                var missingSum: Float = 0
                for pc in chordPCSet {
                    if peak[pc] < 0.22 {
                        missingSum += (0.22 - peak[pc]) / 0.22
                    }
                }
                let missingPenalty = (missingSum / Float(max(1, chordPCSet.count))) * 0.34

                // Penalty for strong audible pitch classes NOT explained by this chord.
                // Non-chord tones (including non-chord bass notes) must carry real weight so a 2-note
                // power chord (like B5/G) never steals a genuine full chord (like Gmaj7 or Em).
                var unexplainedSum: Float = 0
                for pc in activePCs where !chordPCSet.contains(pc) {
                    if let bass = frame.bassPitchClass, bass.rawValue == pc {
                        unexplainedSum += peak[pc] * 0.65
                    } else {
                        unexplainedSum += peak[pc]
                    }
                }
                let unexplainedPenalty = min(0.55, unexplainedSum * 0.22)

                var score = cosine - missingPenalty - unexplainedPenalty - quality.detectionBias

                // Reward root or chord-tone alignment with the detected left-hand bass.
                if let bass = frame.bassPitchClass {
                    if bass == root {
                        score += 0.11 * frame.bassStrength
                    } else if chordPCSet.contains(bass.rawValue) {
                        score += 0.04 * frame.bassStrength
                    }
                }

                if score > bestScore {
                    secondScore = bestScore
                    bestScore = score
                    bestRoot = root
                    bestQuality = quality
                } else if score > secondScore {
                    secondScore = score
                }
            }
        }

        guard bestScore > 0.25 else {
            return ChordEstimate(
                symbol: nil,
                bassPitchClass: frame.bassPitchClass,
                bassMidiNote: frame.bassMidiNote,
                activeMidiNotes: frame.activeMidiNotes,
                confidence: max(0, Double(bestScore)),
                chroma: frame.chroma
            )
        }

        // Attach slash bass whenever the detected left-hand bottom note differs from the chord root
        // and carries clear low-register energy (supports inversions like C/E, C/G AND pedal chords like Bb9/F).
        let slashBass: PitchClass? = {
            guard let bass = frame.bassPitchClass,
                  bass != bestRoot,
                  frame.bassStrength >= 0.30 else {
                return nil
            }
            return bass
        }()

        let margin = max(0, bestScore - max(0, secondScore))
        let confidence = min(0.99, max(0.25, Double(bestScore * 0.85 + margin * 1.1)))

        return ChordEstimate(
            symbol: ChordSymbol(root: bestRoot, quality: bestQuality, bass: slashBass),
            bassPitchClass: frame.bassPitchClass ?? bestRoot,
            bassMidiNote: frame.bassMidiNote,
            activeMidiNotes: frame.activeMidiNotes,
            confidence: confidence,
            chroma: frame.chroma
        )
    }

    // MARK: - Defining-Tone Gating & Bass Extraction

    private static func passesDefiningToneGate(
        root: PitchClass,
        quality: ChordQuality,
        peak: [Float]
    ) -> Bool {
        func energy(_ semitone: Int) -> Float {
            peak[root.transposed(by: semitone).rawValue]
        }

        switch quality {
        case .major:
            // Allow soft or omitted 5ths (common after 3rd-harmonic subtraction, shell voicings, or room EQ)
            // while still requiring a clear major 3rd.
            return energy(4) >= 0.16 && (energy(7) >= 0.08 || (peak[root.rawValue] >= 0.35 && energy(4) >= 0.24))
        case .minor:
            return energy(3) >= 0.16 && (energy(7) >= 0.08 || (peak[root.rawValue] >= 0.35 && energy(3) >= 0.24))
        case .diminished:
            return energy(3) >= 0.28 && energy(6) >= 0.28 && energy(7) < 0.25
        case .augmented:
            return energy(4) >= 0.28 && energy(8) >= 0.28 && energy(7) < 0.25
        case .sus2:
            return energy(2) >= 0.32 && energy(7) >= 0.22 && energy(3) < 0.20 && energy(4) < 0.20
        case .sus4:
            return energy(5) >= 0.32 && energy(7) >= 0.22 && energy(3) < 0.20 && energy(4) < 0.20
        case .power5:
            // Only emit a bare 2-note power chord when NO third or other chord tones are sounding.
            let activeCount = (0..<12).filter { peak[$0] >= 0.24 }.count
            return activeCount <= 2 && energy(7) >= 0.40 && energy(3) < 0.16 && energy(4) < 0.16
        case .sixth:
            return energy(4) >= 0.26 && energy(9) >= 0.34
        case .minorSixth:
            return energy(3) >= 0.26 && energy(9) >= 0.34
        case .dominant7:
            return energy(4) >= 0.26 && energy(10) >= 0.32
        case .major7:
            return energy(4) >= 0.26 && energy(11) >= 0.34
        case .minor7:
            return energy(3) >= 0.26 && energy(10) >= 0.32
        case .minorMajor7:
            return energy(3) >= 0.26 && energy(11) >= 0.36
        case .diminished7:
            return energy(3) >= 0.26 && energy(6) >= 0.28 && energy(9) >= 0.28
        case .halfDiminished7:
            return energy(3) >= 0.26 && energy(6) >= 0.28 && energy(10) >= 0.28
        case .add9:
            return energy(4) >= 0.26 && energy(2) >= 0.34 && energy(10) < 0.24 && energy(11) < 0.24
        case .minorAdd9:
            return energy(3) >= 0.26 && energy(2) >= 0.34 && energy(10) < 0.24
        case .dominant9:
            return energy(4) >= 0.24 && energy(10) >= 0.28 && energy(2) >= 0.28
        case .major9:
            return energy(4) >= 0.24 && energy(11) >= 0.30 && energy(2) >= 0.28
        case .minor9:
            return energy(3) >= 0.24 && energy(10) >= 0.28 && energy(2) >= 0.28
        case .dominant11:
            return energy(10) >= 0.28 && energy(5) >= 0.30
        case .minor11:
            return energy(3) >= 0.24 && energy(10) >= 0.28 && energy(5) >= 0.30
        case .dominant13:
            return energy(4) >= 0.22 && energy(10) >= 0.28 && energy(9) >= 0.30
        case .major13:
            return energy(4) >= 0.22 && energy(11) >= 0.30 && energy(9) >= 0.30
        case .sevenSus4:
            return energy(5) >= 0.30 && energy(10) >= 0.30 && energy(4) < 0.20
        case .sevenSharp9:
            return energy(4) >= 0.24 && energy(10) >= 0.28 && energy(3) >= 0.28
        case .sevenFlat9:
            return energy(4) >= 0.24 && energy(10) >= 0.28 && energy(1) >= 0.28
        case .sevenSharp5:
            return energy(4) >= 0.24 && energy(10) >= 0.28 && energy(8) >= 0.28
        case .sevenFlat5:
            return energy(4) >= 0.24 && energy(10) >= 0.28 && energy(6) >= 0.28
        }
    }

    private static func detectLowestBassNote(midiStrengths: [Int: Float]) -> (Int?, Float) {
        // Focus on bass / left-hand piano & guitar low register: E1 (28) through E4 (64).
        let lowCandidates = midiStrengths.filter { $0.key >= 28 && $0.key <= 64 }
        guard let strongest = lowCandidates.max(by: { $0.value < $1.value }), strongest.value > 0.08 else {
            return (nil, 0)
        }

        // Among notes carrying at least 42% of the strongest low-register amplitude, pick the LOWEST pitch
        // (so left-hand bass notes win over upper chord tones in the middle register!).
        let threshold = strongest.value * 0.42
        let lowestStrong = lowCandidates
            .filter { $0.value >= threshold }
            .min(by: { $0.key < $1.key })

        guard let picked = lowestStrong else { return (strongest.key, 0.5) }
        let ratio = min(1.0, picked.value / max(0.01, strongest.value))
        return (picked.key, ratio)
    }

    private static func extractActiveMidiNotes(midiStrengths: [Int: Float], bassMidi: Int?) -> [Int] {
        guard let peakVal = midiStrengths.values.max(), peakVal > 0.05 else { return [] }
        let threshold = peakVal * 0.32
        var picked = midiStrengths
            .filter { $0.value >= threshold && $0.key >= 33 && $0.key <= 84 }
            .sorted { $0.value > $1.value }
            .prefix(6)
            .map(\.key)

        if let bassMidi, !picked.contains(bassMidi) {
            picked.append(bassMidi)
        }
        return picked.sorted()
    }

    private static let emptyFrame = ChromaFrameResult(
        chroma: Array(repeating: 0, count: 12),
        peakNormalizedChroma: Array(repeating: 0, count: 12),
        bassPitchClass: nil,
        bassMidiNote: nil,
        bassStrength: 0,
        activeMidiNotes: [],
        rmsEnergy: 0
    )
}
