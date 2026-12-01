//
//  PianoScoreNotation.swift
//  BigNote
//

import Foundation

// MARK: - Notation Preferences (Letters / German / Do-Re-Mi)

nonisolated enum NoteNamingStyle: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case letters = "letters"
    case german = "german"
    case solfege = "solfege"

    static let storageKey = "bignote.noteNamingStyle"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .letters: "C D E"
        case .german: "German (H)"
        case .solfege: "Do Re Mi"
        }
    }

    var longDisplayName: String {
        switch self {
        case .letters: "Standard Letters (C D E F G A B)"
        case .german: "German Notation (C D E F G A H)"
        case .solfege: "Fixed Do-Re-Mi (Solfège)"
        }
    }

    func pitchClassName(_ pc: PitchClass, preferFlats: Bool = false) -> String {
        switch self {
        case .letters:
            return pc.displayName(preferFlats: preferFlats)
        case .german:
            switch pc {
            case .c: return "C"
            case .cSharp: return preferFlats ? "Des" : "Cis"
            case .d: return "D"
            case .dSharp: return preferFlats ? "Es" : "Dis"
            case .e: return "E"
            case .f: return "F"
            case .fSharp: return preferFlats ? "Ges" : "Fis"
            case .g: return "G"
            case .gSharp: return preferFlats ? "As" : "Gis"
            case .a: return "A"
            case .aSharp: return preferFlats ? "B" : "Ais"
            case .b: return "H"
            }
        case .solfege:
            switch pc {
            case .c: return "Do"
            case .cSharp: return preferFlats ? "Re♭" : "Do♯"
            case .d: return "Re"
            case .dSharp: return preferFlats ? "Mi♭" : "Re♯"
            case .e: return "Mi"
            case .f: return "Fa"
            case .fSharp: return preferFlats ? "Sol♭" : "Fa♯"
            case .g: return "Sol"
            case .gSharp: return preferFlats ? "La♭" : "Sol♯"
            case .a: return "La"
            case .aSharp: return preferFlats ? "Si♭" : "La♯"
            case .b: return "Si"
            }
        }
    }

    func shortMidiLabel(midi: Int, preferFlats: Bool = false) -> String {
        let pc = PitchClass.from(midiNote: midi)
        return pitchClassName(pc, preferFlats: preferFlats)
    }

    func fullMidiLabel(midi: Int, preferFlats: Bool = false) -> String {
        let pc = PitchClass.from(midiNote: midi)
        let octave = (midi / 12) - 1
        return "\(pitchClassName(pc, preferFlats: preferFlats))\(octave)"
    }
}

// MARK: - Piano Hand Assignment

nonisolated enum PianoHand: Int, CaseIterable, Codable, Hashable, Sendable {
    case auto = 0
    case right = 1
    case left = 2

    var shortLabel: String {
        switch self {
        case .auto: "Auto"
        case .right: "RH"
        case .left: "LH"
        }
    }

    var displayName: String {
        switch self {
        case .auto: "Auto Split"
        case .right: "Right Hand (Treble)"
        case .left: "Left Hand (Bass)"
        }
    }
}

// MARK: - Key Signature & Enharmonic Spelling

nonisolated enum ScoreAccidental: String, Codable, Hashable, Sendable {
    case none
    case sharp
    case flat
    case natural

    var symbol: String {
        switch self {
        case .none: ""
        case .sharp: "♯"
        case .flat: "♭"
        case .natural: "♮"
        }
    }

    var alterInt: Int {
        switch self {
        case .sharp: 1
        case .flat: -1
        case .none, .natural: 0
        }
    }
}

nonisolated struct KeySignatureSpec: Hashable, Sendable {
    let root: PitchClass
    let isMinor: Bool
    /// Positive = sharps (1...7), negative = flats (-1...-7), 0 = C major / A minor.
    let fifths: Int

    var prefersFlats: Bool { fifths < 0 }
    var accidentalCount: Int { abs(fifths) }

    var displayName: String {
        let name = root.displayName(preferFlats: prefersFlats)
        return isMinor ? "\(name) Minor" : "\(name) Major"
    }

    var shortSummary: String {
        if fifths == 0 { return "0 ♯/♭" }
        return fifths > 0 ? "\(fifths)♯" : "\(-fifths)♭"
    }

    /// Diatonic alteration (-1, 0, +1) for each letter step C=0, D=1, E=2, F=3, G=4, A=5, B=6.
    var stepAlterations: [Int] {
        var alts = [0, 0, 0, 0, 0, 0, 0]
        // Order of sharps: F(3), C(0), G(4), D(1), A(5), E(2), B(6)
        let sharpOrder = [3, 0, 4, 1, 5, 2, 6]
        // Order of flats: B(6), E(2), A(5), D(1), G(4), C(0), F(3)
        let flatOrder = [6, 2, 5, 1, 4, 0, 3]
        if fifths > 0 {
            for i in 0..<min(7, fifths) { alts[sharpOrder[i]] = 1 }
        } else if fifths < 0 {
            for i in 0..<min(7, -fifths) { alts[flatOrder[i]] = -1 }
        }
        return alts
    }

    /// Staff positions relative to Middle C (C4 = 0) for rendering key signature accidentals on Treble clef.
    /// Treble lines: E4=2, G4=4, B4=6, D5=8, F5=10.
    var trebleAccidentalPositions: [Int] {
        if fifths > 0 {
            let positions = [10, 7, 11, 8, 5, 9, 6] // F5, C5, G5, D5, A4, E5, B4
            return Array(positions.prefix(min(7, fifths)))
        } else if fifths < 0 {
            let positions = [6, 9, 5, 8, 4, 7, 3] // B4, E5, A4, D5, G4, C5, F4
            return Array(positions.prefix(min(7, -fifths)))
        }
        return []
    }

    /// Staff positions relative to Middle C (C4 = 0) for rendering key signature accidentals on Bass clef.
    /// Bass lines: G2=-10, B2=-8, D3=-6, F3=-4, A3=-2.
    var bassAccidentalPositions: [Int] {
        if fifths > 0 {
            let positions = [-4, -7, -3, -6, -9, -5, -8] // F3, C3, G3, D3, A2, E3, B2
            return Array(positions.prefix(min(7, fifths)))
        } else if fifths < 0 {
            let positions = [-8, -5, -9, -6, -10, -7, -11] // B2, E3, A2, D3, G2, C3, F2
            return Array(positions.prefix(min(7, -fifths)))
        }
        return []
    }

    static func from(root: PitchClass, isMinor: Bool) -> KeySignatureSpec {
        // Map major tonic (or relative major for minor keys) to circle-of-fifths index (-5...6).
        let majorRoot = isMinor ? root.transposed(by: 3) : root
        let fifthsMap: [PitchClass: Int] = [
            .c: 0,
            .g: 1,
            .d: 2,
            .a: 3,
            .e: 4,
            .b: 5,
            .fSharp: 6,
            .f: -1,
            .aSharp: -2, // Bb
            .dSharp: -3, // Eb
            .gSharp: -4, // Ab
            .cSharp: -5  // Db
        ]
        let f = fifthsMap[majorRoot] ?? 0
        return KeySignatureSpec(root: root, isMinor: isMinor, fifths: f)
    }

    static func from(fifths: Int, isMinor: Bool) -> KeySignatureSpec {
        let clamped = max(-7, min(7, fifths))
        let majorPC = ((clamped * 7) % 12 + 12) % 12
        let majorRoot = PitchClass(rawValue: majorPC) ?? .c
        let root = isMinor ? majorRoot.transposed(by: -3) : majorRoot
        return KeySignatureSpec(root: root, isMinor: isMinor, fifths: clamped)
    }

    /// Spells a MIDI pitch into diatonic step (0=C..6=B), octave, alter (-1/0/+1), and staff position (C4=0).
    func spell(midiPitch: Int) -> (step: Int, octave: Int, alter: Int, staffPosition: Int) {
        let clamped = max(21, min(108, midiPitch))
        let pc = ((clamped % 12) + 12) % 12
        let baseOctave = (clamped / 12) - 1
        let alts = stepAlterations
        let naturalPCs = [0, 2, 4, 5, 7, 9, 11]

        // 1. Prefer an exact match in the key signature's diatonic scale.
        for step in 0..<7 {
            let diatonicPC = ((naturalPCs[step] + alts[step]) % 12 + 12) % 12
            if diatonicPC == pc {
                var oct = baseOctave
                if step == 6 && alts[step] == 1 && pc == 0 { oct -= 1 } // B#
                if step == 0 && alts[step] == -1 && pc == 11 { oct += 1 } // Cb
                let pos = (oct - 4) * 7 + step
                return (step, oct, alts[step], pos)
            }
        }

        // 2. Chromatic tone: use natural if natural exists, else sharp/flat matching key direction.
        for step in 0..<7 where naturalPCs[step] == pc {
            let pos = (baseOctave - 4) * 7 + step
            return (step, baseOctave, 0, pos)
        }

        // Black key outside current key signature.
        if prefersFlats {
            let flatStepMap: [Int: Int] = [1: 1, 3: 2, 6: 4, 8: 5, 10: 6] // Db, Eb, Gb, Ab, Bb
            let step = flatStepMap[pc] ?? 0
            let pos = (baseOctave - 4) * 7 + step
            return (step, baseOctave, -1, pos)
        } else {
            let sharpStepMap: [Int: Int] = [1: 0, 3: 1, 6: 3, 8: 4, 10: 5] // C#, D#, F#, G#, A#
            let step = sharpStepMap[pc] ?? 0
            let pos = (baseOctave - 4) * 7 + step
            return (step, baseOctave, 1, pos)
        }
    }
}

// MARK: - Roman Numeral Harmonic Analysis (Piano Ink Pro Harmony)

nonisolated enum RomanNumeralAnalyzer {
    /// Returns a functional Roman numeral symbol (e.g., "I", "ii7", "V7", "vi", "♭VII", "IV/V") for a chord in a key.
    static func numeral(for chord: ChordSymbol, keyRoot: PitchClass, isMinor: Bool) -> String {
        let interval = keyRoot.interval(to: chord.root)

        let majorTable: [Int: (numeral: String, accidental: String)] = [
            0: ("I", ""),
            1: ("II", "♭"),
            2: ("II", ""),
            3: ("III", "♭"),
            4: ("III", ""),
            5: ("IV", ""),
            6: ("IV", "♯"),
            7: ("V", ""),
            8: ("VI", "♭"),
            9: ("VI", ""),
            10: ("VII", "♭"),
            11: ("VII", "")
        ]

        let minorTable: [Int: (numeral: String, accidental: String)] = [
            0: ("I", ""),
            1: ("II", "♭"),
            2: ("II", ""),
            3: ("III", ""),
            4: ("III", "♯"),
            5: ("IV", ""),
            6: ("IV", "♯"),
            7: ("V", ""),
            8: ("VI", ""),
            9: ("VI", "♯"),
            10: ("VII", ""),
            11: ("VII", "♯")
        ]

        let entry = (isMinor ? minorTable[interval] : majorTable[interval]) ?? ("I", "")
        let isLower = chord.quality.isMinorFamily
            || chord.quality == .diminished
            || chord.quality == .diminished7
            || chord.quality == .halfDiminished7
        let baseNumeral = isLower ? entry.numeral.lowercased() : entry.numeral

        let qualityTag: String
        switch chord.quality {
        case .major, .minor, .power5:
            qualityTag = ""
        case .major7, .major9, .major13:
            qualityTag = "maj7"
        case .minor7, .minor9, .minor11:
            qualityTag = "7"
        case .dominant7, .dominant9, .dominant11, .dominant13, .sevenFlat9, .sevenSharp9, .sevenFlat5, .sevenSharp5:
            qualityTag = "7"
        case .diminished:
            qualityTag = "°"
        case .diminished7:
            qualityTag = "°7"
        case .halfDiminished7:
            qualityTag = "ø7"
        case .augmented:
            qualityTag = "+"
        case .sus2:
            qualityTag = "sus2"
        case .sus4, .sevenSus4:
            qualityTag = "sus4"
        case .sixth, .minorSixth:
            qualityTag = "6"
        case .add9, .minorAdd9:
            qualityTag = "add9"
        case .minorMajor7:
            qualityTag = "mM7"
        }

        var result = entry.accidental + baseNumeral + qualityTag

        if let bass = chord.bass, bass != chord.root {
            let bassIntervalFromRoot = chord.root.interval(to: bass)
            if bassIntervalFromRoot == 3 || bassIntervalFromRoot == 4 {
                result += "⁶"
            } else if bassIntervalFromRoot == 7 {
                result += "⁶₄"
            } else {
                let bassDegree = (isMinor ? minorTable[keyRoot.interval(to: bass)] : majorTable[keyRoot.interval(to: bass)])
                if let bd = bassDegree {
                    result += "/\(bd.accidental)\(bd.numeral)"
                }
            }
        }
        return result
    }
}

// MARK: - Quantized Two-Hand Score Data Model

nonisolated enum NoteDurationValue: Int, CaseIterable, Codable, Hashable, Sendable {
    case whole = 16
    case half = 8
    case quarter = 4
    case eighth = 2
    case sixteenth = 1

    var beats: Double { Double(rawValue) / 4.0 }

    var musicXMLType: String {
        switch self {
        case .whole: "whole"
        case .half: "half"
        case .quarter: "quarter"
        case .eighth: "eighth"
        case .sixteenth: "16th"
        }
    }

    var isHollowHead: Bool {
        self == .whole || self == .half
    }

    var hasStem: Bool {
        self != .whole
    }

    var flagCount: Int {
        switch self {
        case .eighth: 1
        case .sixteenth: 2
        default: 0
        }
    }

    /// Maps a duration in 16th-note ticks to the cleanest rhythmic notation value + optional dot.
    static func bestFit(sixteenths: Int) -> (value: NoteDurationValue, isDotted: Bool) {
        switch sixteenths {
        case 15...: return (.whole, false)
        case 11...14: return (.half, true)
        case 8...10: return (.half, false)
        case 6...7: return (.quarter, true)
        case 4...5: return (.quarter, false)
        case 3: return (.eighth, true)
        case 2: return (.eighth, false)
        default: return (.sixteenth, false)
        }
    }
}

nonisolated struct SpelledScoreNote: Identifiable, Hashable, Sendable {
    let id: UUID
    let midiPitch: Int
    let step: Int          // 0=C ... 6=B
    let octave: Int
    let alter: Int         // -1, 0, +1
    let staffPosition: Int // Diatonic steps relative to Middle C (C4 = 0)
    let accidental: ScoreAccidental
    let hand: PianoHand
    let startTime: Double
    let duration: Double
    let velocity: Int

    var stepLetter: String {
        ["C", "D", "E", "F", "G", "A", "B"][max(0, min(6, step))]
    }
}

nonisolated struct ScoreChordAnnotation: Identifiable, Hashable, Sendable {
    let id: UUID
    let beatOffset: Double
    let startTime: Double
    let symbol: ChordSymbol
    let romanNumeral: String
}

nonisolated struct ScoreEvent: Identifiable, Hashable, Sendable {
    let id: UUID
    let beatOffset: Double
    let durationBeats: Double
    let startTime: Double
    let endTime: Double
    let value: NoteDurationValue
    let isDotted: Bool
    let notes: [SpelledScoreNote] // Empty means rest!

    var isRest: Bool { notes.isEmpty }
}

nonisolated struct ScoreMeasure: Identifiable, Hashable, Sendable {
    let id: Int // 1-based measure number
    let measureNumber: Int
    let startTime: Double
    let endTime: Double
    let beatsPerMeasure: Double
    let chords: [ScoreChordAnnotation]
    let trebleEvents: [ScoreEvent]
    let bassEvents: [ScoreEvent]
}

nonisolated struct ScorePlayableNote: Identifiable, Hashable, Sendable {
    let id: UUID
    let midiPitch: Int
    let startTime: Double
    let duration: Double
    let velocity: Int
    let hand: PianoHand

    var endTime: Double { startTime + duration }
}

nonisolated struct QuantizedPianoScore: Sendable {
    let title: String
    let artist: String
    let bpm: Double
    let timeSignatureNumerator: Int
    let timeSignatureDenominator: Int
    let keySpec: KeySignatureSpec
    let measures: [ScoreMeasure]
    let totalDuration: Double
    let playableNotes: [ScorePlayableNote]
    let minMidiPitch: Int
    let maxMidiPitch: Int

    var measureCount: Int { measures.count }
    var timeSignatureDisplay: String { "\(timeSignatureNumerator)/\(timeSignatureDenominator)" }
}

// MARK: - Two-Hand Score Quantizer

nonisolated enum ScoreQuantizer {
    /// Builds a complete two-hand quantized Grand Staff score & playable note list from song data.
    static func buildScore(
        title: String,
        artist: String,
        bpm: Double,
        timeSignatureNumerator: Int,
        timeSignatureDenominator: Int,
        keyRoot: PitchClass,
        keyIsMinor: Bool,
        transposeSemitones: Int,
        duration: Double,
        midiNotes: [ExtractedMidiNote],
        chords: [(startTime: Double, endTime: Double, symbol: ChordSymbol)],
        splitPointMidi: Int = 60
    ) -> QuantizedPianoScore {
        let safeBPM = max(40.0, min(240.0, bpm))
        let num = max(1, min(12, timeSignatureNumerator))
        let den = [2, 4, 8].contains(timeSignatureDenominator) ? timeSignatureDenominator : 4
        let quarterDur = 60.0 / safeBPM
        let beatDur = quarterDur * (4.0 / Double(den))
        let measureDur = beatDur * Double(num)
        let beatsInQuarters = Double(num) * (4.0 / Double(den))
        let sixteenthsPerMeasure = max(4, Int((beatsInQuarters * 4.0).rounded()))

        let effectiveKeyRoot = keyRoot.transposed(by: transposeSemitones)
        let keySpec = KeySignatureSpec.from(root: effectiveKeyRoot, isMinor: keyIsMinor)

        // 1. Gather raw notes (apply transposition; synthesize two-hand piano backing from chords if MIDI is empty).
        let sourceNotes: [ExtractedMidiNote]
        if !midiNotes.isEmpty {
            sourceNotes = midiNotes.map { note in
                ExtractedMidiNote(
                    midiPitch: max(21, min(108, note.midiPitch + transposeSemitones)),
                    startTime: max(0, note.startTime),
                    duration: max(0.08, note.duration),
                    velocity: note.velocity,
                    handRaw: note.handRaw
                )
            }
        } else {
            sourceNotes = synthesizeFallbackPianoNotes(from: chords, transposeSemitones: transposeSemitones)
        }

        // 2. Smart LH / RH Hand Separation (respects explicit handRaw from MIDI/MusicXML/ScoreLibrary).
        let playableNotes = assignHands(to: sourceNotes, splitPointMidi: splitPointMidi)

        // 3. Determine total duration and measure count.
        let lastNoteEnd = playableNotes.map(\.endTime).max() ?? 0
        let lastChordEnd = chords.map(\.endTime).max() ?? 0
        let effectiveDuration = max(duration, lastNoteEnd, lastChordEnd, measureDur)
        let measureCount = max(1, min(320, Int(ceil(effectiveDuration / max(0.25, measureDur)))))

        // 4. Bucket notes and chord annotations into measures.
        var trebleBuckets: [[ScorePlayableNote]] = Array(repeating: [], count: measureCount)
        var bassBuckets: [[ScorePlayableNote]] = Array(repeating: [], count: measureCount)

        for note in playableNotes {
            let mIdx = max(0, min(measureCount - 1, Int(floor((note.startTime + 0.02) / measureDur))))
            if note.hand == .left {
                bassBuckets[mIdx].append(note)
            } else {
                trebleBuckets[mIdx].append(note)
            }
        }

        var measures: [ScoreMeasure] = []
        measures.reserveCapacity(measureCount)

        for mIdx in 0..<measureCount {
            let mStart = Double(mIdx) * measureDur
            let mEnd = mStart + measureDur

            let measureChords: [ScoreChordAnnotation] = chords
                .filter { $0.startTime >= mStart - 0.06 && $0.startTime < mEnd - 0.06 }
                .map { item in
                    let transposed = item.symbol.transposed(by: transposeSemitones)
                    let beatOff = max(0, (item.startTime - mStart) / max(0.05, beatDur))
                    let rn = RomanNumeralAnalyzer.numeral(for: transposed, keyRoot: effectiveKeyRoot, isMinor: keyIsMinor)
                    return ScoreChordAnnotation(
                        id: UUID(),
                        beatOffset: beatOff,
                        startTime: item.startTime,
                        symbol: transposed,
                        romanNumeral: rn
                    )
                }

            let trebleEvents = quantizeStaffMeasure(
                notes: trebleBuckets[mIdx],
                measureStart: mStart,
                measureDur: measureDur,
                sixteenthsPerMeasure: sixteenthsPerMeasure,
                keySpec: keySpec
            )
            let bassEvents = quantizeStaffMeasure(
                notes: bassBuckets[mIdx],
                measureStart: mStart,
                measureDur: measureDur,
                sixteenthsPerMeasure: sixteenthsPerMeasure,
                keySpec: keySpec
            )

            measures.append(
                ScoreMeasure(
                    id: mIdx + 1,
                    measureNumber: mIdx + 1,
                    startTime: mStart,
                    endTime: mEnd,
                    beatsPerMeasure: beatsInQuarters,
                    chords: measureChords,
                    trebleEvents: trebleEvents,
                    bassEvents: bassEvents
                )
            )
        }

        let pitches = playableNotes.map(\.midiPitch)
        let minP = pitches.min() ?? 48
        let maxP = pitches.max() ?? 72

        return QuantizedPianoScore(
            title: title,
            artist: artist,
            bpm: safeBPM,
            timeSignatureNumerator: num,
            timeSignatureDenominator: den,
            keySpec: keySpec,
            measures: measures,
            totalDuration: Double(measureCount) * measureDur,
            playableNotes: playableNotes.sorted { $0.startTime < $1.startTime },
            minMidiPitch: minP,
            maxMidiPitch: maxP
        )
    }

    // MARK: - Hand Separation

    private static func assignHands(to notes: [ExtractedMidiNote], splitPointMidi: Int) -> [ScorePlayableNote] {
        let sorted = notes.sorted {
            if abs($0.startTime - $1.startTime) > 0.03 { return $0.startTime < $1.startTime }
            return $0.midiPitch < $1.midiPitch
        }

        var lastRHCenter = Double(splitPointMidi + 7)
        var lastLHCenter = Double(splitPointMidi - 10)
        var result: [ScorePlayableNote] = []
        result.reserveCapacity(sorted.count)

        for note in sorted {
            let hand: PianoHand
            if note.handRaw == PianoHand.right.rawValue {
                hand = .right
            } else if note.handRaw == PianoHand.left.rawValue {
                hand = .left
            } else {
                // Dynamic voice-leading split around Middle C (splitPointMidi).
                if note.midiPitch >= splitPointMidi + 2 {
                    hand = .right
                } else if note.midiPitch <= splitPointMidi - 4 {
                    hand = .left
                } else {
                    let distRH = abs(Double(note.midiPitch) - lastRHCenter)
                    let distLH = abs(Double(note.midiPitch) - lastLHCenter)
                    hand = distRH <= distLH ? .right : .left
                }
            }

            if hand == .right {
                lastRHCenter = lastRHCenter * 0.7 + Double(note.midiPitch) * 0.3
            } else {
                lastLHCenter = lastLHCenter * 0.7 + Double(note.midiPitch) * 0.3
            }

            result.append(
                ScorePlayableNote(
                    id: UUID(),
                    midiPitch: note.midiPitch,
                    startTime: note.startTime,
                    duration: note.duration,
                    velocity: note.velocity,
                    hand: hand
                )
            )
        }
        return result
    }

    // MARK: - Rhythmic Quantization per Staff Measure

    private static func quantizeStaffMeasure(
        notes: [ScorePlayableNote],
        measureStart: Double,
        measureDur: Double,
        sixteenthsPerMeasure: Int,
        keySpec: KeySignatureSpec
    ) -> [ScoreEvent] {
        let sixteenthDur = measureDur / Double(sixteenthsPerMeasure)

        // Empty measure → single whole/full-bar rest.
        guard !notes.isEmpty else {
            let fit = NoteDurationValue.bestFit(sixteenths: sixteenthsPerMeasure)
            return [
                ScoreEvent(
                    id: UUID(),
                    beatOffset: 0,
                    durationBeats: Double(sixteenthsPerMeasure) / 4.0,
                    startTime: measureStart,
                    endTime: measureStart + measureDur,
                    value: fit.value,
                    isDotted: fit.isDotted,
                    notes: []
                )
            ]
        }

        // Group simultaneous notes quantized to the nearest 16th-note slot.
        var slotMap: [Int: [ScorePlayableNote]] = [:]
        for note in notes {
            let rel = max(0, note.startTime - measureStart)
            let slot = max(0, min(sixteenthsPerMeasure - 1, Int((rel / max(0.01, sixteenthDur)).rounded())))
            slotMap[slot, default: []].append(note)
        }

        let sortedSlots = slotMap.keys.sorted()
        var events: [ScoreEvent] = []
        var cursorSlot = 0
        // Measure-scoped accidental state: maps (octave * 7 + step) -> current alter (-1/0/+1)
        var measureAlterState: [Int: Int] = [:]
        let keyAlts = keySpec.stepAlterations

        for (idx, slot) in sortedSlots.enumerated() {
            // Insert leading rest if there's a gap >= an eighth note (2 sixteenths).
            if slot > cursorSlot {
                let gap = slot - cursorSlot
                if gap >= 2 {
                    appendRests(
                        fromSlot: cursorSlot,
                        sixteenths: gap,
                        measureStart: measureStart,
                        sixteenthDur: sixteenthDur,
                        into: &events
                    )
                }
            }

            let group = slotMap[slot] ?? []
            // Deduplicate identical MIDI pitches in the same chord slot.
            var uniqueByPitch: [Int: ScorePlayableNote] = [:]
            for n in group {
                if let existing = uniqueByPitch[n.midiPitch] {
                    if n.duration > existing.duration { uniqueByPitch[n.midiPitch] = n }
                } else {
                    uniqueByPitch[n.midiPitch] = n
                }
            }
            let chordNotes = uniqueByPitch.values.sorted { $0.midiPitch < $1.midiPitch }

            let nextSlot = (idx + 1 < sortedSlots.count) ? sortedSlots[idx + 1] : sixteenthsPerMeasure
            let maxAvailSlots = max(1, nextSlot - slot)
            let rawDurSec = chordNotes.map(\.duration).max() ?? sixteenthDur * 4
            let rawSlots = max(1, Int((rawDurSec / max(0.01, sixteenthDur)).rounded()))
            let clampedSlots = max(1, min(maxAvailSlots, rawSlots))
            let fit = NoteDurationValue.bestFit(sixteenths: clampedSlots)

            let spelled: [SpelledScoreNote] = chordNotes.map { n in
                let s = keySpec.spell(midiPitch: n.midiPitch)
                let stateKey = s.octave * 7 + s.step
                let expectedAlter = measureAlterState[stateKey] ?? keyAlts[s.step]
                let accidental: ScoreAccidental
                if s.alter != expectedAlter {
                    measureAlterState[stateKey] = s.alter
                    if s.alter == 1 { accidental = .sharp }
                    else if s.alter == -1 { accidental = .flat }
                    else { accidental = .natural }
                } else {
                    accidental = .none
                }
                return SpelledScoreNote(
                    id: n.id,
                    midiPitch: n.midiPitch,
                    step: s.step,
                    octave: s.octave,
                    alter: s.alter,
                    staffPosition: s.staffPosition,
                    accidental: accidental,
                    hand: n.hand,
                    startTime: n.startTime,
                    duration: n.duration,
                    velocity: n.velocity
                )
            }

            let evStart = measureStart + Double(slot) * sixteenthDur
            let evEnd = evStart + Double(clampedSlots) * sixteenthDur
            events.append(
                ScoreEvent(
                    id: UUID(),
                    beatOffset: Double(slot) / 4.0,
                    durationBeats: Double(clampedSlots) / 4.0,
                    startTime: evStart,
                    endTime: evEnd,
                    value: fit.value,
                    isDotted: fit.isDotted,
                    notes: spelled
                )
            )
            cursorSlot = slot + clampedSlots
        }

        // Trailing rest if substantial room remains in the measure.
        if sixteenthsPerMeasure - cursorSlot >= 2 {
            appendRests(
                fromSlot: cursorSlot,
                sixteenths: sixteenthsPerMeasure - cursorSlot,
                measureStart: measureStart,
                sixteenthDur: sixteenthDur,
                into: &events
            )
        }

        return events
    }

    private static func appendRests(
        fromSlot: Int,
        sixteenths: Int,
        measureStart: Double,
        sixteenthDur: Double,
        into events: inout [ScoreEvent]
    ) {
        var remaining = sixteenths
        var slot = fromSlot
        let chunks = [16, 8, 4, 2, 1]
        for size in chunks {
            while remaining >= size {
                let fit = NoteDurationValue.bestFit(sixteenths: size)
                let start = measureStart + Double(slot) * sixteenthDur
                let end = start + Double(size) * sixteenthDur
                events.append(
                    ScoreEvent(
                        id: UUID(),
                        beatOffset: Double(slot) / 4.0,
                        durationBeats: Double(size) / 4.0,
                        startTime: start,
                        endTime: end,
                        value: fit.value,
                        isDotted: fit.isDotted,
                        notes: []
                    )
                )
                slot += size
                remaining -= size
            }
        }
    }

    private static func synthesizeFallbackPianoNotes(
        from chords: [(startTime: Double, endTime: Double, symbol: ChordSymbol)],
        transposeSemitones: Int
    ) -> [ExtractedMidiNote] {
        var notes: [ExtractedMidiNote] = []
        for item in chords {
            let sym = item.symbol.transposed(by: transposeSemitones)
            let dur = max(0.35, (item.endTime - item.startTime) * 0.92)
            // Left hand bass root + fifth.
            let bass = 36 + sym.effectiveBass.rawValue
            notes.append(ExtractedMidiNote(midiPitch: bass, startTime: item.startTime, duration: dur, velocity: 88, handRaw: PianoHand.left.rawValue))
            notes.append(ExtractedMidiNote(midiPitch: bass + 12, startTime: item.startTime, duration: dur, velocity: 78, handRaw: PianoHand.left.rawValue))
            // Right hand upper voicing.
            let upper = sym.auditionMidiNotes().filter { $0 >= 60 }
            let rhPitches = upper.isEmpty ? sym.auditionMidiNotes().map { $0 + 12 } : upper
            for p in rhPitches {
                notes.append(ExtractedMidiNote(midiPitch: p, startTime: item.startTime, duration: dur, velocity: 92, handRaw: PianoHand.right.rawValue))
            }
        }
        return notes
    }
}

// MARK: - Edit Score Grid Rebuilder (Time Signature & Key Signature Corrections)

@MainActor
enum ScoreGridRebuilder {
    /// Applies Piano Ink-style time signature, key signature, and BPM corrections,
    /// recomputing the song's beat grid and bar-aligned chord markers cleanly.
    static func applyCorrections(
        to song: Song,
        timeSignatureNumerator: Int,
        timeSignatureDenominator: Int,
        keyRoot: PitchClass,
        keyIsMinor: Bool,
        bpm: Double
    ) {
        let clampedNum = max(1, min(12, timeSignatureNumerator))
        let clampedDen = [2, 4, 8].contains(timeSignatureDenominator) ? timeSignatureDenominator : 4
        let clampedBPM = max(40.0, min(240.0, bpm))

        let gridChanged = (song.timeSignatureNumerator != clampedNum)
            || (song.timeSignatureDenominator != clampedDen)
            || abs(song.bpm - clampedBPM) > 0.25

        song.timeSignatureNumerator = clampedNum
        song.timeSignatureDenominator = clampedDen
        song.detectedKeyRoot = keyRoot
        song.detectedKeyIsMinor = keyIsMinor
        song.bpm = clampedBPM

        guard gridChanged else { return }

        let quarterDur = 60.0 / clampedBPM
        let beatDur = quarterDur * (4.0 / Double(clampedDen))
        let measureDur = beatDur * Double(clampedNum)
        let totalDur = max(song.duration, measureDur)

        // Rebuild beat markers for the new time signature & tempo.
        song.beats.removeAll()
        var t = 0.0
        var beatIdx = 0
        while t < totalDur + 0.01 && beatIdx < 4000 {
            let barIndex = (beatIdx / clampedNum) + 1
            let beatInBar = (beatIdx % clampedNum) + 1
            song.beats.append(
                BeatMarker(
                    timestamp: t,
                    barIndex: barIndex,
                    beatInBar: beatInBar,
                    isDownbeat: beatInBar == 1
                )
            )
            t += beatDur
            beatIdx += 1
        }

        // Re-align existing chord bar & beat indices onto the updated grid.
        for chord in song.chords {
            let beatFloat = max(0, chord.startTime / max(0.05, beatDur))
            let totalBeats = Int(beatFloat.rounded(.down))
            chord.barIndex = (totalBeats / clampedNum) + 1
            chord.beatInBar = (totalBeats % clampedNum) + 1
        }
    }
}
