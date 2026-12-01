//
//  PianoScoreLibrary.swift
//  BigNote
//

import Foundation

nonisolated enum ScoreDifficulty: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case beginner = "Beginner"
    case intermediate = "Intermediate"
    case advanced = "Advanced"

    var id: String { rawValue }
}

nonisolated struct CuratedPianoScore: Identifiable, Sendable {
    let id: String
    let title: String
    let composer: String
    let era: String
    let difficulty: ScoreDifficulty
    let bpm: Double
    let timeSignatureNumerator: Int
    let timeSignatureDenominator: Int
    let keyRoot: PitchClass
    let keyIsMinor: Bool
    let colorSeed: Int
    let subtitle: String
    let notes: [ExtractedMidiNote]

    var duration: Double {
        max(8.0, (notes.map { $0.startTime + $0.duration }.max() ?? 16.0) + 0.6)
    }

    var keyDisplay: String {
        let spec = KeySignatureSpec.from(root: keyRoot, isMinor: keyIsMinor)
        return spec.displayName
    }

    var timeSignatureDisplay: String {
        "\(timeSignatureNumerator)/\(timeSignatureDenominator)"
    }
}

/// Openly-licensed public-domain classical & ragtime piano scores with authentic two-hand MIDI note data.
nonisolated enum PianoScoreLibrary {
    static let catalog: [CuratedPianoScore] = [
        bachPreludeInC(),
        satieGymnopedieNo1(),
        beethovenFurElise(),
        pachelbelCanonInD(),
        chopinPreludeEMinor(),
        beethovenMoonlightSonata(),
        mozartSonataK545(),
        joplinTheEntertainer()
    ]

    // MARK: - Helper Builder

    private static func note(
        _ pitch: Int,
        beat: Double,
        beats: Double,
        bpm: Double,
        hand: PianoHand,
        velocity: Int = 88
    ) -> ExtractedMidiNote {
        let spb = 60.0 / bpm
        return ExtractedMidiNote(
            midiPitch: pitch,
            startTime: beat * spb,
            duration: max(0.08, beats * spb * 0.94),
            velocity: velocity,
            handRaw: hand.rawValue
        )
    }

    // MARK: - 1. J.S. Bach — Prelude in C Major (BWV 846)

    private static func bachPreludeInC() -> CuratedPianoScore {
        let bpm = 76.0
        // Authentic opening 8-bar progression of BWV 846: [LH bass, LH mid, RH1, RH2, RH3]
        let patterns: [[Int]] = [
            [48, 52, 55, 60, 64], // Bar 1: C
            [48, 50, 57, 62, 65], // Bar 2: Dm7/C
            [47, 50, 55, 62, 65], // Bar 3: G7/B
            [48, 52, 55, 60, 64], // Bar 4: C
            [48, 52, 57, 64, 69], // Bar 5: Am/C
            [48, 50, 54, 57, 62], // Bar 6: D7/C
            [47, 50, 55, 62, 67], // Bar 7: G/B
            [47, 48, 52, 55, 60], // Bar 8: Cmaj7/B
            [45, 48, 52, 55, 60], // Bar 9: Am7
            [42, 45, 50, 54, 60], // Bar 10: D7/F#
            [43, 47, 50, 55, 59], // Bar 11: G
            [43, 46, 52, 55, 61], // Bar 12: C#dim7/G
            [41, 45, 50, 57, 62], // Bar 13: Dm/F
            [41, 44, 50, 53, 59], // Bar 14: Fdim7
            [40, 43, 48, 55, 60], // Bar 15: C/E
            [40, 41, 45, 48, 53]  // Bar 16: Fmaj7/E
        ]

        var notes: [ExtractedMidiNote] = []
        for (barIdx, p) in patterns.enumerated() {
            let barStart = Double(barIdx) * 4.0
            for half in 0..<2 {
                let base = barStart + Double(half) * 2.0
                // Left hand holds bass + inner voice.
                notes.append(note(p[0], beat: base, beats: 1.95, bpm: bpm, hand: .left, velocity: 78))
                notes.append(note(p[1], beat: base + 0.25, beats: 1.70, bpm: bpm, hand: .left, velocity: 74))
                // Right hand ripples 16th-note arpeggio.
                notes.append(note(p[2], beat: base + 0.50, beats: 0.30, bpm: bpm, hand: .right, velocity: 84))
                notes.append(note(p[3], beat: base + 0.75, beats: 0.30, bpm: bpm, hand: .right, velocity: 88))
                notes.append(note(p[4], beat: base + 1.00, beats: 0.30, bpm: bpm, hand: .right, velocity: 92))
                notes.append(note(p[2], beat: base + 1.25, beats: 0.30, bpm: bpm, hand: .right, velocity: 82))
                notes.append(note(p[3], beat: base + 1.50, beats: 0.30, bpm: bpm, hand: .right, velocity: 86))
                notes.append(note(p[4], beat: base + 1.75, beats: 0.30, bpm: bpm, hand: .right, velocity: 90))
            }
        }

        return CuratedPianoScore(
            id: "bach-prelude-c",
            title: "Prelude in C Major (BWV 846)",
            composer: "J.S. Bach",
            era: "Baroque",
            difficulty: .beginner,
            bpm: bpm,
            timeSignatureNumerator: 4,
            timeSignatureDenominator: 4,
            keyRoot: .c,
            keyIsMinor: false,
            colorSeed: 0,
            subtitle: "Flowing two-hand broken chord study from The Well-Tempered Clavier",
            notes: notes
        )
    }

    // MARK: - 2. Erik Satie — Gymnopédie No. 1

    private static func satieGymnopedieNo1() -> CuratedPianoScore {
        let bpm = 74.0
        var notes: [ExtractedMidiNote] = []

        // 16 bars in 3/4: alternating Gmaj7 & Dmaj7 waltz accompaniment + signature floating melody.
        for bar in 0..<16 {
            let b = Double(bar) * 3.0
            let isG = (bar % 2 == 0)
            let bass = isG ? 43 : 38 // G2 or D2
            let chord = isG ? [54, 59, 62] : [54, 57, 61] // F#3-B3-D4 vs F#3-A3-C#4

            notes.append(note(bass, beat: b, beats: 2.9, bpm: bpm, hand: .left, velocity: 72))
            for c in chord {
                notes.append(note(c, beat: b + 1.0, beats: 1.9, bpm: bpm, hand: .left, velocity: 68))
            }
        }

        // Melody enters on Bar 5 (beat 12).
        let melody: [(pitch: Int, beat: Double, dur: Double)] = [
            (78, 13.0, 1.0), (81, 14.0, 1.0), // F#5 A5
            (79, 15.0, 1.0), (78, 16.0, 1.0), (73, 17.0, 1.0), // G5 F#5 C#5
            (71, 18.0, 1.0), (73, 19.0, 1.0), (74, 20.0, 1.0), // B4 C#5 D5
            (69, 21.0, 3.0), // A4
            (66, 24.0, 3.0), // F#4
            (66, 27.0, 3.0), // F#4
            (66, 30.0, 3.0), // F#4
            (66, 33.0, 3.0), // F#4
            (78, 37.0, 1.0), (81, 38.0, 1.0),
            (79, 39.0, 1.0), (78, 40.0, 1.0), (73, 41.0, 1.0),
            (71, 42.0, 1.0), (73, 43.0, 1.0), (74, 44.0, 1.0),
            (69, 45.0, 3.0)
        ]
        for m in melody {
            notes.append(note(m.pitch, beat: m.beat, beats: m.dur, bpm: bpm, hand: .right, velocity: 86))
        }

        return CuratedPianoScore(
            id: "satie-gymnopedie-1",
            title: "Gymnopédie No. 1",
            composer: "Erik Satie",
            era: "Impressionist",
            difficulty: .beginner,
            bpm: bpm,
            timeSignatureNumerator: 3,
            timeSignatureDenominator: 4,
            keyRoot: .d,
            keyIsMinor: false,
            colorSeed: 2,
            subtitle: "Dreamy 3/4 waltz chords with a serene singing right-hand line",
            notes: notes
        )
    }

    // MARK: - 3. Beethoven — Für Elise (WoO 59)

    private static func beethovenFurElise() -> CuratedPianoScore {
        let bpm = 114.0
        var notes: [ExtractedMidiNote] = []

        // Opening motif & A section in 3/4 (scaled cleanly to eighth/quarter pulse).
        let rhEvents: [(Int, Double, Double)] = [
            // Pickup + phrase 1 (Am -> E7 -> Am)
            (76, 0.0, 0.5), (75, 0.5, 0.5),
            (76, 1.0, 0.5), (75, 1.5, 0.5), (76, 2.0, 0.5), (71, 2.5, 0.5), (74, 3.0, 0.5), (72, 3.5, 0.5),
            (69, 4.0, 1.5), (60, 5.5, 0.5), (64, 6.0, 0.5), (69, 6.5, 0.5),
            (71, 7.0, 1.5), (64, 8.5, 0.5), (68, 9.0, 0.5), (71, 9.5, 0.5),
            (72, 10.0, 1.5), (64, 11.5, 0.5), (76, 12.0, 0.5), (75, 12.5, 0.5),
            // Phrase 2 resolution
            (76, 13.0, 0.5), (75, 13.5, 0.5), (76, 14.0, 0.5), (71, 14.5, 0.5), (74, 15.0, 0.5), (72, 15.5, 0.5),
            (69, 16.0, 1.5), (60, 17.5, 0.5), (64, 18.0, 0.5), (69, 18.5, 0.5),
            (71, 19.0, 1.5), (64, 20.5, 0.5), (72, 21.0, 0.5), (71, 21.5, 0.5),
            (69, 22.0, 2.0)
        ]
        for e in rhEvents {
            notes.append(note(e.0, beat: e.1, beats: e.2, bpm: bpm, hand: .right, velocity: 90))
        }

        // Authentic arpeggiated LH accompaniment (A2-E3-A3, E2-E3-G#3, A2-E3-A3).
        let lhArps: [(Double, [Int])] = [
            (4.0, [45, 52, 57]),
            (7.0, [40, 52, 56]),
            (10.0, [45, 52, 57]),
            (16.0, [45, 52, 57]),
            (19.0, [40, 52, 56]),
            (22.0, [45, 52, 57])
        ]
        for (start, pitches) in lhArps {
            for (i, p) in pitches.enumerated() {
                notes.append(note(p, beat: start + Double(i) * 0.5, beats: 0.65, bpm: bpm, hand: .left, velocity: 74))
            }
        }

        return CuratedPianoScore(
            id: "beethoven-fur-elise",
            title: "Für Elise (WoO 59)",
            composer: "Ludwig van Beethoven",
            era: "Classical",
            difficulty: .beginner,
            bpm: bpm,
            timeSignatureNumerator: 3,
            timeSignatureDenominator: 4,
            keyRoot: .a,
            keyIsMinor: true,
            colorSeed: 4,
            subtitle: "Iconic A-minor theme with rolling left-hand arpeggios",
            notes: notes
        )
    }

    // MARK: - 4. Pachelbel — Canon in D

    private static func pachelbelCanonInD() -> CuratedPianoScore {
        let bpm = 68.0
        var notes: [ExtractedMidiNote] = []

        // 8-chord ground bass cycle repeated twice with building melody: D - A - Bm - F#m - G - D - G - A.
        let bassRoots = [50, 45, 47, 42, 43, 38, 43, 45] // D3 A2 B2 F#2 G2 D2 G2 A2
        let upperChords: [[Int]] = [
            [66, 69], [64, 69], [62, 66], [61, 66],
            [59, 62], [62, 66], [59, 67], [61, 69]
        ]

        // Cycle 1: Warm chordal opening (4 bars = 2 beats per chord)
        for (i, bPitch) in bassRoots.enumerated() {
            let beat = Double(i) * 2.0
            notes.append(note(bPitch, beat: beat, beats: 1.9, bpm: bpm, hand: .left, velocity: 78))
            notes.append(note(bPitch + 7, beat: beat + 1.0, beats: 0.95, bpm: bpm, hand: .left, velocity: 68))
            for u in upperChords[i] {
                notes.append(note(u, beat: beat, beats: 1.9, bpm: bpm, hand: .right, velocity: 84))
            }
        }

        // Cycle 2: Classic lyrical quarter-note variation.
        let melodicLine: [Int] = [
            74, 73, 74, 66, 67, 69, 67, 66,
            62, 64, 66, 67, 69, 71, 73, 74,
            71, 69, 71, 73, 74, 73, 71, 69,
            67, 66, 64, 67, 66, 64, 62, 61
        ]
        for (i, bPitch) in bassRoots.enumerated() {
            let beat = 16.0 + Double(i) * 2.0
            notes.append(note(bPitch, beat: beat, beats: 1.9, bpm: bpm, hand: .left, velocity: 80))
            notes.append(note(bPitch + 12, beat: beat + 0.5, beats: 0.5, bpm: bpm, hand: .left, velocity: 68))
            notes.append(note(bPitch + 7, beat: beat + 1.0, beats: 0.95, bpm: bpm, hand: .left, velocity: 70))
        }
        for (idx, m) in melodicLine.enumerated() {
            notes.append(note(m, beat: 16.0 + Double(idx) * 0.5, beats: 0.48, bpm: bpm, hand: .right, velocity: 90))
        }

        return CuratedPianoScore(
            id: "pachelbel-canon-d",
            title: "Canon in D (Piano Arr.)",
            composer: "Johann Pachelbel",
            era: "Baroque",
            difficulty: .beginner,
            bpm: bpm,
            timeSignatureNumerator: 4,
            timeSignatureDenominator: 4,
            keyRoot: .d,
            keyIsMinor: false,
            colorSeed: 3,
            subtitle: "Timeless 8-chord ground bass progression with lyrical right-hand variation",
            notes: notes
        )
    }

    // MARK: - 5. Frédéric Chopin — Prelude in E Minor (Op. 28, No. 4)

    private static func chopinPreludeEMinor() -> CuratedPianoScore {
        let bpm = 66.0
        var notes: [ExtractedMidiNote] = []

        // Descending chromatic left-hand eighth-note chords!
        let lhChords: [(bar: Int, half: Int, pitches: [Int])] = [
            (0, 0, [43, 47, 52]), (0, 1, [43, 47, 52]), // Em/G
            (1, 0, [42, 45, 51]), (1, 1, [42, 45, 50]), // B7/F# -> D#->D
            (2, 0, [41, 45, 50]), (2, 1, [41, 44, 50]), // Dm/F -> Fdim
            (3, 0, [40, 44, 50]), (3, 1, [40, 44, 48]), // E7 -> Am/E
            (4, 0, [40, 45, 48]), (4, 1, [38, 45, 48]), // Am/E -> D7
            (5, 0, [38, 42, 48]), (5, 1, [38, 42, 47]), // D7 -> G
            (6, 0, [36, 40, 47]), (6, 1, [35, 42, 47]), // Cmaj7 -> B7
            (7, 0, [40, 47, 52]), (7, 1, [40, 47, 52])  // Em
        ]

        for block in lhChords {
            let startBeat = Double(block.bar) * 4.0 + Double(block.half) * 2.0
            for eighth in 0..<4 {
                let beat = startBeat + Double(eighth) * 0.5
                for p in block.pitches {
                    notes.append(note(p, beat: beat, beats: 0.45, bpm: bpm, hand: .left, velocity: 68))
                }
            }
        }

        // Poignant sighing RH melody.
        let melody: [(Int, Double, Double)] = [
            (71, 0.0, 3.0), (72, 3.0, 1.0), // B4 -> C5
            (71, 4.0, 3.0), (72, 7.0, 1.0),
            (71, 8.0, 2.5), (69, 10.5, 1.5), // B4 -> A4
            (69, 12.0, 3.0), (71, 15.0, 1.0),
            (69, 16.0, 3.0), (67, 19.0, 1.0),
            (66, 20.0, 3.0), (67, 23.0, 1.0),
            (64, 24.0, 2.0), (63, 26.0, 2.0),
            (64, 28.0, 4.0)
        ]
        for m in melody {
            notes.append(note(m.0, beat: m.1, beats: m.2, bpm: bpm, hand: .right, velocity: 90))
        }

        return CuratedPianoScore(
            id: "chopin-prelude-em",
            title: "Prelude in E Minor (Op. 28 No. 4)",
            composer: "Frédéric Chopin",
            era: "Romantic",
            difficulty: .intermediate,
            bpm: bpm,
            timeSignatureNumerator: 4,
            timeSignatureDenominator: 4,
            keyRoot: .e,
            keyIsMinor: true,
            colorSeed: 7,
            subtitle: "Expressive chromatic voice-leading chords beneath a lyrical soprano melody",
            notes: notes
        )
    }

    // MARK: - 6. Beethoven — Moonlight Sonata (Op. 27 No. 2, 1st Movement)

    private static func beethovenMoonlightSonata() -> CuratedPianoScore {
        let bpm = 58.0
        var notes: [ExtractedMidiNote] = []

        // 8 bars of iconic C# minor triplet ostinato + octave bass + haunting G#4 dotted melody.
        struct BarSpec {
            let lhOctave: Int
            let triplet: [Int]
            let melody: [(Int, Double, Double)]
        }

        let bars: [BarSpec] = [
            BarSpec(lhOctave: 37, triplet: [56, 61, 64], melody: []), // C#m
            BarSpec(lhOctave: 35, triplet: [56, 61, 64], melody: []), // C#m/B
            BarSpec(lhOctave: 33, triplet: [57, 61, 64], melody: []), // A -> D/F#
            BarSpec(lhOctave: 32, triplet: [56, 60, 66], melody: []), // G#7
            BarSpec(lhOctave: 37, triplet: [56, 61, 64], melody: [(68, 3.0, 0.75), (68, 3.75, 0.25)]), // G#4 pickup
            BarSpec(lhOctave: 37, triplet: [56, 61, 64], melody: [(68, 0.0, 3.0), (68, 3.0, 0.75), (68, 3.75, 0.25)]),
            BarSpec(lhOctave: 32, triplet: [56, 63, 66], melody: [(69, 0.0, 2.0), (69, 2.0, 2.0)]),
            BarSpec(lhOctave: 37, triplet: [56, 61, 64], melody: [(68, 0.0, 2.0), (64, 2.0, 2.0)])
        ]

        for (barIdx, spec) in bars.enumerated() {
            let barStart = Double(barIdx) * 4.0
            notes.append(note(spec.lhOctave, beat: barStart, beats: 3.9, bpm: bpm, hand: .left, velocity: 76))
            notes.append(note(spec.lhOctave + 12, beat: barStart, beats: 3.9, bpm: bpm, hand: .left, velocity: 72))

            // 4 beats × 3 triplet eighth-notes = 12 notes per bar.
            for beat in 0..<4 {
                for t in 0..<3 {
                    let b = barStart + Double(beat) + Double(t) / 3.0
                    notes.append(note(spec.triplet[t], beat: b, beats: 0.34, bpm: bpm, hand: .right, velocity: 70))
                }
            }

            for m in spec.melody {
                notes.append(note(m.0, beat: barStart + m.1, beats: m.2, bpm: bpm, hand: .right, velocity: 96))
            }
        }

        return CuratedPianoScore(
            id: "beethoven-moonlight-1",
            title: "Moonlight Sonata (1st Mvt)",
            composer: "Ludwig van Beethoven",
            era: "Classical",
            difficulty: .intermediate,
            bpm: bpm,
            timeSignatureNumerator: 4,
            timeSignatureDenominator: 4,
            keyRoot: .cSharp,
            keyIsMinor: true,
            colorSeed: 1,
            subtitle: "Deep left-hand octaves, hypnotic triplets, and the haunting G# motif",
            notes: notes
        )
    }

    // MARK: - 7. W.A. Mozart — Piano Sonata No. 16 in C Major (K. 545)

    private static func mozartSonataK545() -> CuratedPianoScore {
        let bpm = 122.0
        var notes: [ExtractedMidiNote] = []

        // 8 bars of crisp Alberti bass + sparkling classical melody.
        let alberti: [[Int]] = [
            [48, 55, 52, 55], // Bar 1: C
            [48, 55, 52, 55], // Bar 2: C
            [47, 55, 50, 55], // Bar 3: G7/B
            [48, 55, 52, 55], // Bar 4: C
            [48, 57, 53, 57], // Bar 5: F/C
            [48, 55, 52, 55], // Bar 6: C
            [50, 55, 53, 55], // Bar 7: G7/D
            [48, 55, 52, 55]  // Bar 8: C
        ]

        for (bar, pattern) in alberti.enumerated() {
            let base = Double(bar) * 4.0
            for half in 0..<2 {
                for i in 0..<4 {
                    notes.append(note(pattern[i], beat: base + Double(half) * 2.0 + Double(i) * 0.5, beats: 0.45, bpm: bpm, hand: .left, velocity: 74))
                }
            }
        }

        let rh: [(Int, Double, Double)] = [
            (72, 0.0, 2.0), (76, 2.0, 1.0), (79, 3.0, 1.0),
            (71, 4.0, 1.5), (72, 5.5, 0.25), (74, 5.75, 0.25), (72, 6.0, 1.0),
            (81, 8.0, 2.0), (79, 10.0, 1.0), (72, 11.0, 1.0),
            (79, 12.0, 1.0), (77, 13.0, 0.5), (76, 13.5, 0.5), (74, 14.0, 1.0),
            // Sparkling scale run
            (81, 16.0, 0.5), (79, 16.5, 0.5), (77, 17.0, 0.5), (76, 17.5, 0.5),
            (74, 18.0, 0.5), (72, 18.5, 0.5), (71, 19.0, 0.5), (69, 19.5, 0.5),
            (67, 20.0, 1.0), (72, 21.0, 1.0), (76, 22.0, 1.0), (79, 23.0, 1.0),
            (77, 24.0, 1.0), (74, 25.0, 1.0), (71, 26.0, 1.0), (74, 27.0, 1.0),
            (72, 28.0, 4.0)
        ]
        for r in rh {
            notes.append(note(r.0, beat: r.1, beats: r.2, bpm: bpm, hand: .right, velocity: 92))
        }

        return CuratedPianoScore(
            id: "mozart-sonata-k545",
            title: "Sonata in C Major (K. 545)",
            composer: "W.A. Mozart",
            era: "Classical",
            difficulty: .intermediate,
            bpm: bpm,
            timeSignatureNumerator: 4,
            timeSignatureDenominator: 4,
            keyRoot: .c,
            keyIsMinor: false,
            colorSeed: 5,
            subtitle: "Crisp Alberti bass paired with bright classical scales & phrasing",
            notes: notes
        )
    }

    // MARK: - 8. Scott Joplin — The Entertainer (Ragtime)

    private static func joplinTheEntertainer() -> CuratedPianoScore {
        let bpm = 86.0
        var notes: [ExtractedMidiNote] = []

        // 8 bars in 2/4: iconic stride boom-chick LH + syncopated ragtime RH!
        let strideBars: [(bass: Int, chord: [Int])] = [
            (36, [48, 52, 55]), // C
            (41, [48, 53, 57]), // F
            (36, [48, 52, 55]), // C
            (43, [47, 50, 55]), // G7
            (36, [48, 52, 55]), // C
            (41, [48, 53, 57]), // F
            (43, [47, 50, 55]), // G7
            (36, [48, 52, 55])  // C
        ]

        for (bar, s) in strideBars.enumerated() {
            let b = Double(bar) * 2.0
            // Beat 1: low stride bass
            notes.append(note(s.bass, beat: b, beats: 0.45, bpm: bpm, hand: .left, velocity: 90))
            // Beat 1.5: mid chord
            for c in s.chord { notes.append(note(c, beat: b + 0.5, beats: 0.42, bpm: bpm, hand: .left, velocity: 78)) }
            // Beat 2: fifth bass
            notes.append(note(s.bass + 7, beat: b + 1.0, beats: 0.45, bpm: bpm, hand: .left, velocity: 86))
            // Beat 2.5: mid chord
            for c in s.chord { notes.append(note(c, beat: b + 1.5, beats: 0.42, bpm: bpm, hand: .left, velocity: 78)) }
        }

        // Syncopated ragtime right-hand theme (with octave/sixth harmonies).
        let rhRag: [([Int], Double, Double)] = [
            ([62], 0.0, 0.25), ([63], 0.25, 0.25), ([64], 0.5, 0.25), ([72], 0.75, 0.5), ([64], 1.25, 0.25), ([72], 1.5, 0.5),
            ([64, 72], 2.0, 0.75), ([72], 2.75, 0.25), ([74], 3.0, 0.25), ([75], 3.25, 0.25), ([76], 3.5, 0.25), ([72], 3.75, 0.25),
            ([74], 4.0, 0.25), ([76], 4.25, 0.5), ([71], 4.75, 0.25), ([74], 5.0, 0.5), ([72], 5.5, 0.5),
            ([62], 6.0, 0.25), ([63], 6.25, 0.25), ([64], 6.5, 0.25), ([72], 6.75, 0.5), ([64], 7.25, 0.25), ([72], 7.5, 0.5),
            ([64, 72], 8.0, 1.0), ([69], 9.0, 0.25), ([67], 9.25, 0.25), ([66], 9.5, 0.25), ([69], 9.75, 0.25),
            ([72], 10.0, 0.25), ([76], 10.25, 0.5), ([74], 10.75, 0.25), ([72], 11.0, 0.25), ([69], 11.25, 0.25), ([74], 11.5, 0.5),
            ([76], 12.0, 0.25), ([72], 12.25, 0.25), ([74], 12.5, 0.25), ([76], 12.75, 0.5), ([71], 13.25, 0.25), ([74], 13.5, 0.5),
            ([64, 67, 72], 14.0, 1.75)
        ]
        for (pitches, beat, dur) in rhRag {
            for p in pitches {
                notes.append(note(p, beat: beat, beats: dur, bpm: bpm, hand: .right, velocity: 96))
            }
        }

        return CuratedPianoScore(
            id: "joplin-entertainer",
            title: "The Entertainer",
            composer: "Scott Joplin",
            era: "Ragtime",
            difficulty: .advanced,
            bpm: bpm,
            timeSignatureNumerator: 2,
            timeSignatureDenominator: 4,
            keyRoot: .c,
            keyIsMinor: false,
            colorSeed: 6,
            subtitle: "Classic stride left-hand jumps with infectious syncopated ragtime rhythms",
            notes: notes
        )
    }
}
