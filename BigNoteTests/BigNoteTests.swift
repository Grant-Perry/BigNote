//
//  BigNoteTests.swift
//  BigNoteTests
//

import Foundation
import Testing
@testable import BigNote

struct BigNoteTests {
    /// Synthesizes a realistic harmonic piano-like signal (fundamental + 2nd/3rd/4th overtones)
    /// to test chord recognition against real-world 3rd-harmonic bleed (e.g., G's 3rd harmonic = D).
    private func synthesizePianoChord(midiNotes: [Int], sampleRate: Double = 48_000, count: Int = 6144) -> [Float] {
        var samples = Array(repeating: Float(0), count: count)
        for midi in midiNotes {
            let f = 440.0 * pow(2.0, Double(midi - 69) / 12.0)
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let tone = sin(2.0 * .pi * f * t)
                    + 0.45 * sin(2.0 * .pi * f * 2.0 * t)
                    + 0.28 * sin(2.0 * .pi * f * 3.0 * t) // 3rd harmonic (a 12th above!)
                    + 0.12 * sin(2.0 * .pi * f * 4.0 * t)
                samples[i] += Float(tone) * 0.15
            }
        }
        return samples
    }

    @Test func chordParsingAndTransposition() {
        let parsed = ChordSymbol.parse("Cmaj7/G")
        #expect(parsed != nil)
        #expect(parsed?.root == .c)
        #expect(parsed?.quality == .major7)
        #expect(parsed?.bass == .g)

        let transposed = parsed?.transposed(by: 2)
        #expect(transposed?.displayName() == "Dmaj7/A")
    }

    @Test func voicingSolverGeneratesPlayableShapesAcrossInstruments() {
        let chord = ChordSymbol(root: .g, quality: .major, bass: nil)
        for instrument in InstrumentType.allCases where instrument.isFretted {
            let voicings = ChordVoicingSolver.frettedVoicings(for: chord, tuning: instrument.defaultTuning)
            #expect(!voicings.isEmpty, "Expected voicings for \(instrument.displayName)")
        }

        let pianoVoicings = ChordVoicingSolver.pianoVoicings(for: chord)
        #expect(pianoVoicings.count >= 3)
    }

    @Test func smartCapoPrefersCapoForAbProgression() {
        let abSong = [
            ChordSymbol(root: .gSharp, quality: .major, bass: nil),
            ChordSymbol(root: .dSharp, quality: .major, bass: nil),
            ChordSymbol(root: .f, quality: .minor, bass: nil),
            ChordSymbol(root: .cSharp, quality: .major, bass: nil)
        ]
        let rec = SmartCapoSolver.recommend(for: abSong, tuning: .guitarStandard)
        #expect(rec.capoFret == 1)
    }

    @Test func cMajorWithRichPianoHarmonicsNeverMisidentifiesAsC9() {
        // Root position C-E-G with realistic piano overtones (G's 3rd harmonic hits D!).
        let rootPos = synthesizePianoChord(midiNotes: [48, 60, 64, 67]) // C3, C4, E4, G4
        let frameRoot = ChromaAnalyzer.analyzeFrame(samples: rootPos, sampleRate: 48_000, fftSize: 8192)
        let estRoot = ChromaAnalyzer.matchChord(frame: frameRoot, extendedVocabulary: true)
        #expect(estRoot.symbol?.root == .c)
        #expect(estRoot.symbol?.quality == .major)
        #expect(estRoot.bassPitchClass == .c)

        // 1st inversion C/E (E in left hand!).
        let firstInv = synthesizePianoChord(midiNotes: [52, 60, 64, 67]) // E3, C4, E4, G4
        let frame1 = ChromaAnalyzer.analyzeFrame(samples: firstInv, sampleRate: 48_000, fftSize: 8192)
        let est1 = ChromaAnalyzer.matchChord(frame: frame1, extendedVocabulary: true)
        #expect(est1.symbol?.root == .c)
        #expect(est1.symbol?.quality == .major)
        #expect(est1.symbol?.bass == .e)

        // 2nd inversion C/G (G in left hand!).
        let secondInv = synthesizePianoChord(midiNotes: [43, 60, 64, 67]) // G2, C4, E4, G4
        let frame2 = ChromaAnalyzer.analyzeFrame(samples: secondInv, sampleRate: 48_000, fftSize: 8192)
        let est2 = ChromaAnalyzer.matchChord(frame: frame2, extendedVocabulary: true)
        #expect(est2.symbol?.root == .c)
        #expect(est2.symbol?.quality == .major)
        #expect(est2.symbol?.bass == .g)
    }

    @Test func detectsBb9OverFSlashChordWithLeftHandBass() {
        // F2 (41) in Left Hand + Bb3 (58), D4 (62), Ab4 (68), C5 (72) in Right Hand = Bb9/F!
        let samples = synthesizePianoChord(midiNotes: [41, 58, 62, 68, 72])
        let frame = ChromaAnalyzer.analyzeFrame(samples: samples, sampleRate: 48_000, fftSize: 8192)
        let est = ChromaAnalyzer.matchChord(frame: frame, extendedVocabulary: true)
        #expect(est.symbol?.root == .aSharp) // Bb
        #expect(est.symbol?.quality == .dominant9)
        #expect(est.symbol?.bass == .f)
        #expect(est.symbol?.displayName(preferFlats: true) == "Bb9/F")
    }

    @Test func gMajor7NeverMisidentifiesAsPowerChordB5OverG() {
        // G2 (43) in Left Hand + B3 (59), D4 (62), F#4 (66) in Right Hand = Gmaj7!
        let samples = synthesizePianoChord(midiNotes: [43, 59, 62, 66])
        let frame = ChromaAnalyzer.analyzeFrame(samples: samples, sampleRate: 48_000, fftSize: 8192)
        let est = ChromaAnalyzer.matchChord(frame: frame, extendedVocabulary: true)
        #expect(est.symbol?.root == .g)
        #expect(est.symbol?.quality == .major7)
        #expect(est.bassPitchClass == .g)
    }

    @Test func chromaAnalyzerDetectsSynthesizedAMinorChord() {
        let samples = synthesizePianoChord(midiNotes: [45, 57, 60, 64]) // A2, A3, C4, E4
        let frame = ChromaAnalyzer.analyzeFrame(samples: samples, sampleRate: 48_000, fftSize: 8192)
        let estimate = ChromaAnalyzer.matchChord(frame: frame, extendedVocabulary: true)
        #expect(estimate.symbol?.root == .a)
        #expect(estimate.symbol?.quality == .minor)
    }

    @Test func instrumentPreferencesDefaultsToPianoOnlyAndKeepsAtLeastOne() {
        let initial = InstrumentPreferences.enabledInstruments(from: InstrumentPreferences.defaultRawValue)
        #expect(initial == [.piano])

        // Cannot disable the last remaining instrument.
        let stillPiano = InstrumentPreferences.toggled(.piano, in: InstrumentPreferences.defaultRawValue)
        #expect(InstrumentPreferences.enabledInstruments(from: stillPiano) == [.piano])

        // Toggling Guitar on adds it cleanly alongside Piano.
        let withGuitar = InstrumentPreferences.toggled(.guitar, in: stillPiano)
        #expect(InstrumentPreferences.enabledInstruments(from: withGuitar) == [.guitar, .piano])

        // Now Piano can be toggled off, leaving Guitar.
        let guitarOnly = InstrumentPreferences.toggled(.piano, in: withGuitar)
        #expect(InstrumentPreferences.enabledInstruments(from: guitarOnly) == [.guitar])
    }

    @Test func midiWriterProducesValidSMFHeader() {
        let notes = [
            ExtractedMidiNote(midiPitch: 60, startTime: 0.0, duration: 0.5, velocity: 90),
            ExtractedMidiNote(midiPitch: 64, startTime: 0.0, duration: 0.5, velocity: 90),
            ExtractedMidiNote(midiPitch: 67, startTime: 0.0, duration: 0.5, velocity: 90)
        ]
        let data = MidiFileWriter.makeMidiData(notes: notes, bpm: 120, trackName: "Test")
        #expect(data.prefix(4) == Data([0x4D, 0x54, 0x68, 0x64])) // "MThd"
        #expect(data.count > 40)
    }

    @Test func midiWriterAndParserRoundTripPreservesNotesAndTempo() throws {
        let notes = [
            ExtractedMidiNote(midiPitch: 48, startTime: 0.0, duration: 1.0, velocity: 82),
            ExtractedMidiNote(midiPitch: 60, startTime: 0.0, duration: 0.5, velocity: 95),
            ExtractedMidiNote(midiPitch: 64, startTime: 0.5, duration: 0.5, velocity: 92),
            ExtractedMidiNote(midiPitch: 67, startTime: 1.0, duration: 1.0, velocity: 96)
        ]
        let data = MidiFileWriter.makeMidiData(notes: notes, bpm: 120, trackName: "RoundTrip")
        let parsed = try MidiFileParser.parse(data: data, fallbackTitle: "Fallback")
        #expect(parsed.title == "RoundTrip")
        #expect(abs(parsed.bpm - 120.0) < 1.0)
        #expect(parsed.tracks.count == 1)
        #expect(parsed.tracks[0].notes.count == 4)
        #expect(parsed.tracks[0].minPitch == 48)
        #expect(parsed.tracks[0].maxPitch == 67)
    }

    @Test func musicXMLWriterAndParserRoundTripTwoHandScore() throws {
        let bach = PianoScoreLibrary.catalog[0]
        let score = ScoreQuantizer.buildScore(
            title: bach.title,
            artist: bach.composer,
            bpm: bach.bpm,
            timeSignatureNumerator: bach.timeSignatureNumerator,
            timeSignatureDenominator: bach.timeSignatureDenominator,
            keyRoot: bach.keyRoot,
            keyIsMinor: bach.keyIsMinor,
            transposeSemitones: 0,
            duration: bach.duration,
            midiNotes: bach.notes,
            chords: []
        )
        #expect(score.measures.count >= 8)
        #expect(score.playableNotes.contains { $0.hand == .left })
        #expect(score.playableNotes.contains { $0.hand == .right })

        let xmlData = MusicXMLWriter.makeMusicXMLData(for: score)
        let reparsed = try MusicXMLParser.parse(data: xmlData, fallbackTitle: "Fallback")
        #expect(reparsed.title == bach.title)
        #expect(reparsed.timeSignatureNumerator == 4)
        #expect(reparsed.timeSignatureDenominator == 4)
        #expect(!reparsed.notes.isEmpty)
        #expect(reparsed.notes.contains { $0.handRaw == PianoHand.left.rawValue })
        #expect(reparsed.notes.contains { $0.handRaw == PianoHand.right.rawValue })
    }

    @Test func romanNumeralAndNotationStylesMatchMusicTheory() {
        // C major key: G7 -> V7, Dm7 -> ii7, C/E -> I⁶
        let g7 = ChordSymbol(root: .g, quality: .dominant7, bass: nil)
        #expect(RomanNumeralAnalyzer.numeral(for: g7, keyRoot: .c, isMinor: false) == "V7")

        let dm7 = ChordSymbol(root: .d, quality: .minor7, bass: nil)
        #expect(RomanNumeralAnalyzer.numeral(for: dm7, keyRoot: .c, isMinor: false) == "ii7")

        let cFirstInv = ChordSymbol(root: .c, quality: .major, bass: .e)
        #expect(RomanNumeralAnalyzer.numeral(for: cFirstInv, keyRoot: .c, isMinor: false) == "I⁶")

        // German & Solfege naming
        #expect(NoteNamingStyle.german.pitchClassName(.b) == "H")
        #expect(NoteNamingStyle.german.pitchClassName(.aSharp, preferFlats: true) == "B")
        #expect(NoteNamingStyle.solfege.pitchClassName(.c) == "Do")
        #expect(NoteNamingStyle.solfege.pitchClassName(.g) == "Sol")
    }

    @Test func pianoScorePDFRendererProducesValidPDF() {
        let satie = PianoScoreLibrary.catalog[1]
        let score = ScoreQuantizer.buildScore(
            title: satie.title,
            artist: satie.composer,
            bpm: satie.bpm,
            timeSignatureNumerator: satie.timeSignatureNumerator,
            timeSignatureDenominator: satie.timeSignatureDenominator,
            keyRoot: satie.keyRoot,
            keyIsMinor: satie.keyIsMinor,
            transposeSemitones: 0,
            duration: satie.duration,
            midiNotes: satie.notes,
            chords: []
        )
        let pdfData = PianoScorePDFRenderer.renderPDF(score: score, showChords: true, showRomanNumerals: true)
        #expect(pdfData.prefix(4) == Data("%PDF".utf8))
        #expect(pdfData.count > 1000)
    }

    @Test func midiExtractorCapturesMelodyNotesBetweenChordsAndRepeatedStrikes() {
        // Synthesize a 2.5s piano phrase at 22,050 Hz:
        // 0.0–0.8s: C major chord (C3=48, E4=64, G4=67)
        // 0.9–1.25s: Single passing melody note A4 (69)
        // 1.35–1.70s: Single passing melody note B4 (71)
        // 1.85–2.10s: Repeated C5 (72) strike 1
        // 2.20–2.45s: Repeated C5 (72) strike 2
        let sr = 22_050.0
        let total = Int(sr * 2.6)
        var samples = Array(repeating: Float(0), count: total)

        func addPianoNote(midi: Int, start: Double, dur: Double, amp: Float = 0.25) {
            let f = 440.0 * pow(2.0, Double(midi - 69) / 12.0)
            let sIdx = Int(start * sr)
            let count = min(total - sIdx, Int(dur * sr))
            guard count > 0 else { return }
            for i in 0..<count {
                let t = Double(i) / sr
                let env = Float(min(1.0, t / 0.01) * exp(-t * 3.2))
                let tone = sin(2.0 * .pi * f * t)
                    + 0.35 * sin(4.0 * .pi * f * t) * exp(-t * 4.0)
                    + 0.15 * sin(6.0 * .pi * f * t) * exp(-t * 6.0)
                samples[sIdx + i] += Float(tone) * env * amp
            }
        }

        // Opening chord
        addPianoNote(midi: 48, start: 0.0, dur: 0.75)
        addPianoNote(midi: 64, start: 0.0, dur: 0.75)
        addPianoNote(midi: 67, start: 0.0, dur: 0.75)
        // Single passing melody notes between chords
        addPianoNote(midi: 69, start: 0.90, dur: 0.32)
        addPianoNote(midi: 71, start: 1.35, dur: 0.32)
        // Repeated C5 strikes
        addPianoNote(midi: 72, start: 1.80, dur: 0.28)
        addPianoNote(midi: 72, start: 2.22, dur: 0.30)

        let extracted = MidiExtractor.extractNotes(samples: samples, sampleRate: sr)
        let pitches = Set(extracted.map(\.midiPitch))
        #expect(pitches.contains(69), "Expected passing melody note A4 (69) to be transcribed")
        #expect(pitches.contains(71), "Expected passing melody note B4 (71) to be transcribed")
        let c5Strikes = extracted.filter { $0.midiPitch == 72 }
        #expect(c5Strikes.count >= 2, "Expected repeated C5 strikes to split into separate notes")
    }

    @Test func dpBeatTrackerAlignsLeadSilenceAndTracksTempoDriftWithoutDrifting() {
        // Synthesize a 40s track with 1.10s leading silence and live tempo drift from 120 -> 125 BPM.
        let sr = 22_050.0
        let duration = 40.0
        let total = Int(sr * duration)
        var samples = Array(repeating: Float(0), count: total)
        var trueBeats: [Double] = []

        var t = 1.10
        var beatIdx = 0
        while t < duration - 0.2 {
            trueBeats.append(t)
            let curBPM = 120.0 + 5.0 * (t / duration)
            let s = Int(t * sr)
            let len = min(total - s, Int(0.14 * sr))
            let isDown = (beatIdx % 4 == 0)
            for n in 0..<len {
                let dt = Double(n) / sr
                let env = Float(exp(-dt * (isDown ? 18.0 : 30.0)))
                samples[s + n] += Float(sin(2.0 * .pi * (isDown ? 85.0 : 210.0) * dt)) * env * (isDown ? 0.6 : 0.3)
            }
            t += 60.0 / curBPM
            beatIdx += 1
        }

        let analysis = BeatAndKeyDetector.analyze(
            samples: samples,
            sampleRate: sr,
            averageChroma: Array(repeating: 1.0 / 12.0, count: 12)
        )

        #expect(analysis.beats.count >= 60)
        // First beat must NOT start 1-2 beats early during the 1.10s leading silence.
        let firstBeat = analysis.beats.first?.timestamp ?? 0
        #expect(abs(firstBeat - 1.10) < 0.06, "Expected first beat near 1.10s, got \(firstBeat)")

        // Beat 50 (deep into the tempo-drifting track) must remain locked within 50ms of the real beat.
        let targetBeat = trueBeats[50]
        let nearestErr = analysis.beats.map { abs($0.timestamp - targetBeat) }.min() ?? 999
        #expect(nearestErr < 0.05, "Expected DP beat tracker to stay locked within 50ms at beat 50, got \(nearestErr)s")
    }

    @Test func detectsQuietRoomChordDespiteDCOffsetAndSubBassRumble() {
        // Quiet room-level C major (~ -52 dBFS, gain 0.0045) buried under a huge DC bias (+0.08)
        // and 25 Hz handling/AC rumble (0.04) that previously pushed peakFloor above all musical notes.
        let sr = 48_000.0
        let count = 6144
        var samples = synthesizePianoChord(midiNotes: [48, 60, 64, 67], sampleRate: sr, count: count)
            .map { $0 * 0.005 }
        for i in 0..<count {
            let t = Double(i) / sr
            samples[i] += 0.08 + Float(0.04 * sin(2.0 * .pi * 25.0 * t))
        }

        let frame = ChromaAnalyzer.analyzeFrame(samples: samples, sampleRate: sr, fftSize: 8192)
        let estimate = ChromaAnalyzer.matchChord(frame: frame, extendedVocabulary: true)
        #expect(estimate.symbol?.root == .c)
        #expect(estimate.symbol?.quality == .major)
    }

    @Test func detectsChordUnderLoudMelodyAndSoftFifth() {
        // Shell C major (C3 + E4, weak G4) while a loud A5 vocal/melody note sings on top.
        let sr = 48_000.0
        let count = 6144
        var samples = Array(repeating: Float(0), count: count)
        let notes: [(midi: Int, amp: Double)] = [
            (48, 0.20), // C3 root
            (64, 0.16), // E4 major 3rd
            (67, 0.03), // very soft G4 5th
            (81, 0.24)  // loud A5 melody note
        ]
        for (midi, amp) in notes {
            let f = 440.0 * pow(2.0, Double(midi - 69) / 12.0)
            for i in 0..<count {
                let t = Double(i) / sr
                samples[i] += Float(sin(2.0 * .pi * f * t) * amp)
            }
        }

        let frame = ChromaAnalyzer.analyzeFrame(samples: samples, sampleRate: sr, fftSize: 8192)
        let estimate = ChromaAnalyzer.matchChord(frame: frame, extendedVocabulary: true)
        #expect(estimate.symbol != nil, "Expected a chord even with soft 5th and loud melody")
        #expect(estimate.symbol?.root == .c || estimate.symbol?.root == .a)
    }

    @Test func rejectsBroadbandRoomNoiseWithoutHallucinatingChords() {
        // Deterministic LCG white noise at moderate room level (~ -42 dBFS) must not emit fake chords.
        var state: UInt64 = 0x1234_5678_9ABC_DEF0
        var noise = Array(repeating: Float(0), count: 6144)
        for i in 0..<noise.count {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let unit = Float(Int64(bitPattern: state) >> 33) / Float(1 << 30)
            noise[i] = unit * 0.012
        }

        let frame = ChromaAnalyzer.analyzeFrame(samples: noise, sampleRate: 48_000, fftSize: 8192)
        let estimate = ChromaAnalyzer.matchChord(frame: frame, extendedVocabulary: true)
        #expect(estimate.symbol == nil, "Broadband noise should not hallucinate a chord")
    }

    @Test func liveMicProcessorDetectsFirstChordImmediatelyAndTracksProgression() {
        let sr = 48_000.0
        let processor = LiveMicDSPProcessor()
        let chunkSize = 2048

        let progression: [(expectedRoot: PitchClass, expectedQuality: ChordQuality, notes: [Int])] = [
            (.c, .major, [48, 60, 64, 67]),
            (.g, .major, [43, 55, 59, 62]),
            (.a, .minor, [45, 57, 60, 64]),
            (.f, .major, [41, 53, 57, 60])
        ]

        var firstDetectedChunk: Int?
        var seenRoots: [PitchClass] = []

        for (stepIdx, chord) in progression.enumerated() {
            // 0.6s per chord at realistic moderate room level (scale 0.025 -> ~ -35 dBFS).
            let totalSamples = Int(sr * 0.6)
            let full = synthesizePianoChord(midiNotes: chord.notes, sampleRate: sr, count: totalSamples)
                .map { $0 * 0.025 }

            var offset = 0
            var chunkIndex = 0
            while offset < full.count {
                let end = min(full.count, offset + chunkSize)
                let slice = Array(full[offset..<end])
                if let update = processor.process(samples: slice, sampleRate: sr, extendedVocabulary: true),
                   let sym = update.estimate.symbol {
                    if stepIdx == 0, firstDetectedChunk == nil, sym.root == .c {
                        firstDetectedChunk = chunkIndex
                    }
                    if seenRoots.last != sym.root {
                        seenRoots.append(sym.root)
                    }
                }
                offset = end
                chunkIndex += 1
            }
        }

        // First chord must land within the first 3 tap chunks (~128ms) of hitting Listen.
        #expect(firstDetectedChunk != nil && firstDetectedChunk! <= 3, "Expected fast first-chord detection, got chunk \(String(describing: firstDetectedChunk))")
        #expect(seenRoots.contains(.c))
        #expect(seenRoots.contains(.g))
        #expect(seenRoots.contains(.a))
        #expect(seenRoots.contains(.f))
    }
}
