//
//  ChordVoicingSolver.swift
//  BigNote
//

import Foundation

nonisolated enum ChordVoicingSolver {
    /// Generates ranked playable voicings for any chord on any fretted instrument and tuning.
    static func frettedVoicings(
        for chord: ChordSymbol,
        tuning: InstrumentTuning,
        maxResults: Int = 6
    ) -> [FretVoicing] {
        let openNotes = tuning.openMidiNotes
        guard !openNotes.isEmpty else { return [] }

        let targetPitchClasses = chord.pitchClasses
        let essentialIntervals = chord.quality.essentialPitchClasses
        let essentialPCs = Set(essentialIntervals.map { chord.root.transposed(by: $0) })

        // Bass instrument focuses on root / bass / arpeggio grip on 4 strings.
        if tuning.instrument == .bass {
            return solveBassVoicings(chord: chord, openNotes: openNotes, maxResults: maxResults)
        }

        var candidates: [FretVoicing] = []
        var seen = Set<[Int]>()

        // Curated open guitar shapes for instant idiomatic top results in Standard tuning.
        if tuning.id == InstrumentTuning.guitarStandard.id,
           let curated = curatedStandardGuitarShapes(for: chord) {
            for shape in curated {
                if seen.insert(shape).inserted,
                   let voicing = buildVoicing(frets: shape, openNotes: openNotes, chord: chord, bonus: 40) {
                    candidates.append(voicing)
                }
            }
        }

        // Algorithmic window search across positions 0...10 (fret span <= 4).
        let stringCount = openNotes.count
        for windowStart in 0...9 {
            let windowEnd = windowStart == 0 ? 4 : windowStart + 3

            // For each string, collect valid fret options in this hand window.
            var perStringOptions: [[Int]] = []
            for stringIndex in 0..<stringCount {
                let openMidi = openNotes[stringIndex]
                var options: [Int] = []

                // Allow open string in low position or banjo drone string.
                let openPC = PitchClass.from(midiNote: openMidi)
                if (windowStart == 0 || (tuning.instrument == .banjo && stringIndex == 0)),
                   targetPitchClasses.contains(openPC) {
                    options.append(0)
                }

                let fretLow = max(1, windowStart)
                for fret in fretLow...windowEnd {
                    let pc = PitchClass.from(midiNote: openMidi + fret)
                    if targetPitchClasses.contains(pc) {
                        options.append(fret)
                    }
                }

                // Allow muting outer low strings (or inner if needed for 6-string).
                if stringCount >= 5 && stringIndex < 2 {
                    options.append(-1)
                } else if options.isEmpty {
                    options.append(-1)
                }

                perStringOptions.append(Array(options.prefix(3)))
            }

            var current = Array(repeating: -1, count: stringCount)
            searchCombinations(
                stringIndex: 0,
                perStringOptions: perStringOptions,
                current: &current,
                openNotes: openNotes,
                chord: chord,
                essentialPCs: essentialPCs,
                seen: &seen,
                results: &candidates
            )
        }

        return candidates
            .sorted { $0.playabilityScore > $1.playabilityScore }
            .prefix(maxResults)
            .map { $0 }
    }

    static func pianoVoicings(for chord: ChordSymbol) -> [PianoVoicing] {
        let baseOctave = 48 // C3
        let rootMidi = baseOctave + chord.root.rawValue
        let intervals = chord.quality.intervals

        let rootPos = intervals.map { rootMidi + $0 }
        let firstInv: [Int] = {
            guard intervals.count >= 3 else { return rootPos }
            var notes = rootPos
            notes[0] += 12
            return notes.sorted()
        }()
        let secondInv: [Int] = {
            guard intervals.count >= 3 else { return rootPos }
            var notes = firstInv
            notes[0] += 12
            return notes.sorted()
        }()

        var voicings: [PianoVoicing] = [
            PianoVoicing(label: "Root Position", midiNotes: normalizedPianoSpan(rootPos), rootMidiNote: rootMidi),
            PianoVoicing(label: "1st Inversion", midiNotes: normalizedPianoSpan(firstInv), rootMidiNote: rootMidi),
            PianoVoicing(label: "2nd Inversion", midiNotes: normalizedPianoSpan(secondInv), rootMidiNote: rootMidi)
        ]

        if let bass = chord.bass, bass != chord.root {
            let slashBass = 48 + bass.rawValue
            let upper = rootPos.map { $0 <= slashBass ? $0 + 12 : $0 }
            let combined = ([slashBass] + upper).sorted()
            voicings.insert(
                PianoVoicing(label: "Slash Voicing", midiNotes: normalizedPianoSpan(combined), rootMidiNote: slashBass),
                at: 0
            )
        }

        // Deduplicate by note array.
        var unique: [PianoVoicing] = []
        var seen = Set<[Int]>()
        for v in voicings where seen.insert(v.midiNotes).inserted {
            unique.append(v)
        }
        return unique
    }

    // MARK: - Private Search Helpers

    private static func normalizedPianoSpan(_ notes: [Int]) -> [Int] {
        guard let lowest = notes.min() else { return notes }
        let shift: Int
        if lowest < 48 { shift = 12 }
        else if lowest > 65 { shift = -12 }
        else { shift = 0 }
        return notes.map { $0 + shift }.sorted()
    }

    private static func solveBassVoicings(
        chord: ChordSymbol,
        openNotes: [Int],
        maxResults: Int
    ) -> [FretVoicing] {
        let bassPC = chord.effectiveBass
        let fifthPC = chord.root.transposed(by: 7)
        var results: [FretVoicing] = []

        for stringIdx in 0..<min(2, openNotes.count) {
            for fret in 0...10 {
                if PitchClass.from(midiNote: openNotes[stringIdx] + fret) == bassPC {
                    var frets = Array(repeating: -1, count: openNotes.count)
                    frets[stringIdx] = fret
                    // Add octave or 5th hint on adjacent string if convenient.
                    if stringIdx + 1 < openNotes.count {
                        let nextOpen = openNotes[stringIdx + 1]
                        if let fifthFret = (0...12).first(where: {
                            abs($0 - fret) <= 3 && PitchClass.from(midiNote: nextOpen + $0) == fifthPC
                        }) {
                            frets[stringIdx + 1] = fifthFret
                        }
                    }
                    if let voicing = buildVoicing(frets: frets, openNotes: openNotes, chord: chord, bonus: 15) {
                        results.append(voicing)
                    }
                }
            }
        }
        return Array(results.sorted { $0.playabilityScore > $1.playabilityScore }.prefix(maxResults))
    }

    private static func searchCombinations(
        stringIndex: Int,
        perStringOptions: [[Int]],
        current: inout [Int],
        openNotes: [Int],
        chord: ChordSymbol,
        essentialPCs: Set<PitchClass>,
        seen: inout Set<[Int]>,
        results: inout [FretVoicing]
    ) {
        if results.count > 90 { return }

        if stringIndex == perStringOptions.count {
            guard isValidPlayableShape(current, openNotes: openNotes, chord: chord, essentialPCs: essentialPCs) else {
                return
            }
            if seen.insert(current).inserted,
               let voicing = buildVoicing(frets: current, openNotes: openNotes, chord: chord, bonus: 0) {
                results.append(voicing)
            }
            return
        }

        for option in perStringOptions[stringIndex] {
            current[stringIndex] = option
            searchCombinations(
                stringIndex: stringIndex + 1,
                perStringOptions: perStringOptions,
                current: &current,
                openNotes: openNotes,
                chord: chord,
                essentialPCs: essentialPCs,
                seen: &seen,
                results: &results
            )
        }
    }

    private static func isValidPlayableShape(
        _ frets: [Int],
        openNotes: [Int],
        chord: ChordSymbol,
        essentialPCs: Set<PitchClass>
    ) -> Bool {
        let activeIndices = frets.indices.filter { frets[$0] >= 0 }
        guard activeIndices.count >= min(3, frets.count) else { return false }

        // Avoid awkward internal muted strings on 4-string instruments.
        if let first = activeIndices.first, let last = activeIndices.last {
            let internalMutes = (first...last).filter { frets[$0] == -1 }.count
            if internalMutes > (frets.count >= 6 ? 1 : 0) { return false }
        }

        // Check finger span.
        let fretted = frets.filter { $0 > 0 }
        if let minF = fretted.min(), let maxF = fretted.max(), (maxF - minF) > 3 {
            return false
        }

        // Verify essential pitch classes are present.
        let soundingPCs = Set(activeIndices.map { PitchClass.from(midiNote: openNotes[$0] + frets[$0]) })
        if !essentialPCs.isSubset(of: soundingPCs) {
            return false
        }

        // Lowest sounding note should match bass (or at least be in chord for small instruments).
        if let lowestIdx = activeIndices.min(by: { openNotes[$0] + frets[$0] < openNotes[$1] + frets[$1] }) {
            let lowestPC = PitchClass.from(midiNote: openNotes[lowestIdx] + frets[lowestIdx])
            if frets.count >= 6 && lowestPC != chord.effectiveBass {
                return false
            }
        }

        return true
    }

    private static func buildVoicing(
        frets: [Int],
        openNotes: [Int],
        chord: ChordSymbol,
        bonus: Double
    ) -> FretVoicing? {
        let fretted = frets.filter { $0 > 0 }
        let minFret = fretted.min() ?? 1
        let maxFret = fretted.max() ?? 1
        let baseFret = maxFret <= 4 ? 1 : minFret

        // Detect barre when multiple strings share the lowest fretted position and > 4 fingers would be needed.
        var barreFret: Int?
        var barreFrom: Int?
        var barreTo: Int?

        let minFretStrings = frets.indices.filter { frets[$0] == minFret }
        if minFret > 0 && minFretStrings.count >= 2 && fretted.count >= 4 {
            let hasOpenBetween = (minFretStrings.first!...minFretStrings.last!).contains { frets[$0] == 0 }
            if !hasOpenBetween {
                barreFret = minFret
                barreFrom = minFretStrings.first
                barreTo = minFretStrings.last
            }
        }

        // Assign ergonomic fingers 1...4.
        var fingers = Array(repeating: 0, count: frets.count)
        var nextFinger = barreFret != nil ? 2 : 1

        if let bFret = barreFret {
            for i in frets.indices where frets[i] == bFret {
                fingers[i] = 1
            }
        }

        let sortedNonBarre = frets.indices
            .filter { frets[$0] > 0 && frets[$0] != barreFret }
            .sorted { a, b in
                if frets[a] != frets[b] { return frets[a] < frets[b] }
                return a < b
            }

        for idx in sortedNonBarre {
            fingers[idx] = min(4, nextFinger)
            nextFinger += 1
        }

        // Reject physically impossible shapes requiring > 4 fingers without valid barre.
        if nextFinger > 5 && barreFret == nil {
            return nil
        }

        // Compute playability score.
        let openCount = frets.filter { $0 == 0 }.count
        let mutedCount = frets.filter { $0 == -1 }.count
        let span = fretted.isEmpty ? 0 : (maxFret - minFret)
        let activeIndices = frets.indices.filter { frets[$0] >= 0 }
        let lowestBassMatch: Double = {
            guard let lowIdx = activeIndices.min(by: { openNotes[$0] + frets[$0] < openNotes[$1] + frets[$1] }) else {
                return 0
            }
            return PitchClass.from(midiNote: openNotes[lowIdx] + frets[lowIdx]) == chord.effectiveBass ? 18 : 0
        }()

        let score = bonus
            + Double(openCount) * 7.5
            + Double(activeIndices.count) * 4.0
            + lowestBassMatch
            - Double(minFret) * 2.4
            - Double(span) * 3.8
            - Double(mutedCount) * 2.5
            - (barreFret != nil ? 6.0 : 0.0)

        let midiNotes = activeIndices.map { openNotes[$0] + frets[$0] }.sorted()
        let label: String
        if baseFret == 1 && openCount > 0 {
            label = "Open"
        } else if barreFret != nil {
            label = "Barre • Fr \(minFret)"
        } else {
            label = "Fret \(baseFret)"
        }

        return FretVoicing(
            frets: frets,
            fingers: fingers,
            baseFret: baseFret,
            barreFret: barreFret,
            barreFromString: barreFrom,
            barreToString: barreTo,
            positionLabel: label,
            playabilityScore: score,
            midiNotes: midiNotes
        )
    }

    private static func curatedStandardGuitarShapes(for chord: ChordSymbol) -> [[Int]]? {
        guard chord.bass == nil else { return nil }
        switch (chord.root, chord.quality) {
        case (.c, .major): return [[-1, 3, 2, 0, 1, 0], [-1, 3, 5, 5, 5, 3]]
        case (.c, .major7): return [[-1, 3, 2, 0, 0, 0], [-1, 3, 5, 4, 5, 3]]
        case (.c, .dominant7): return [[-1, 3, 2, 3, 1, 0]]
        case (.c, .add9): return [[-1, 3, 2, 0, 3, 0], [-1, 3, 2, 0, 3, 3]]
        case (.d, .major): return [[-1, -1, 0, 2, 3, 2]]
        case (.d, .minor): return [[-1, -1, 0, 2, 3, 1]]
        case (.d, .dominant7): return [[-1, -1, 0, 2, 1, 2]]
        case (.d, .major7): return [[-1, -1, 0, 2, 2, 2]]
        case (.d, .minor7): return [[-1, -1, 0, 2, 1, 1]]
        case (.d, .sus2): return [[-1, -1, 0, 2, 3, 0]]
        case (.d, .sus4): return [[-1, -1, 0, 2, 3, 3]]
        case (.e, .major): return [[0, 2, 2, 1, 0, 0]]
        case (.e, .minor): return [[0, 2, 2, 0, 0, 0]]
        case (.e, .dominant7): return [[0, 2, 0, 1, 0, 0], [0, 2, 2, 1, 3, 0]]
        case (.e, .minor7): return [[0, 2, 0, 0, 0, 0], [0, 2, 2, 0, 3, 0]]
        case (.f, .major): return [[1, 3, 3, 2, 1, 1], [-1, -1, 3, 2, 1, 1]]
        case (.f, .major7): return [[-1, -1, 3, 2, 1, 0]]
        case (.g, .major): return [[3, 2, 0, 0, 0, 3], [3, 2, 0, 0, 3, 3]]
        case (.g, .dominant7): return [[3, 2, 0, 0, 0, 1]]
        case (.g, .major7): return [[3, 2, 0, 0, 0, 2]]
        case (.a, .major): return [[-1, 0, 2, 2, 2, 0]]
        case (.a, .minor): return [[-1, 0, 2, 2, 1, 0]]
        case (.a, .dominant7): return [[-1, 0, 2, 0, 2, 0]]
        case (.a, .major7): return [[-1, 0, 2, 1, 2, 0]]
        case (.a, .minor7): return [[-1, 0, 2, 0, 1, 0]]
        case (.a, .sus2): return [[-1, 0, 2, 2, 0, 0]]
        case (.a, .sus4): return [[-1, 0, 2, 2, 3, 0]]
        case (.b, .minor): return [[-1, 2, 4, 4, 3, 2]]
        case (.b, .dominant7): return [[-1, 2, 1, 2, 0, 2]]
        case (.b, .minor7): return [[-1, 2, 0, 2, 0, 2], [-1, 2, 4, 2, 3, 2]]
        default: return nil
        }
    }
}
