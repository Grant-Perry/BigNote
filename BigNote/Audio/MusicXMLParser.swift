//
//  MusicXMLParser.swift
//  BigNote
//

import Foundation

nonisolated struct ParsedMusicXMLScore: Sendable {
    let title: String
    let artist: String
    let bpm: Double
    let timeSignatureNumerator: Int
    let timeSignatureDenominator: Int
    let keyRoot: PitchClass
    let keyIsMinor: Bool
    let duration: Double
    let notes: [ExtractedMidiNote]
    let chords: [AnalyzedChordSegment]
}

nonisolated enum MusicXMLParserError: LocalizedError {
    case invalidXML
    case noNotesFound

    var errorDescription: String? {
        switch self {
        case .invalidXML: "Could not parse this MusicXML file. Make sure it is an uncompressed .musicxml or .xml score."
        case .noNotesFound: "No playable notes were found in this MusicXML score."
        }
    }
}

nonisolated final class MusicXMLParser: NSObject, XMLParserDelegate {
    private var title = ""
    private var creator = ""
    private var divisions: Double = 1.0
    private var bpm: Double = 110.0
    private var timeSigNum = 4
    private var timeSigDen = 4
    private var keyFifths = 0
    private var keyIsMinor = false

    private var currentElement = ""
    private var textBuffer = ""

    private var measureIndex = 0
    private var measureStartBeats = 0.0
    private var cursorBeats = 0.0
    private var lastNoteStartBeats = 0.0
    private var maxMeasureBeats = 0.0

    // Current <note> state
    private var inNote = false
    private var isChord = false
    private var isRest = false
    private var isGrace = false
    private var noteStep = ""
    private var noteAlter = 0
    private var noteOctave = 4
    private var noteDurationDivisions = 0.0
    private var noteStaff = 0

    // Current <backup> / <forward>
    private var inBackup = false
    private var inForward = false
    private var shiftDivisions = 0.0

    // Current <harmony>
    private var inHarmony = false
    private var harmonyRootStep = ""
    private var harmonyRootAlter = 0
    private var harmonyKind = ""
    private var harmonyBassStep = ""
    private var harmonyBassAlter = 0

    private var rawNotes: [(midi: Int, startBeat: Double, durBeats: Double, handRaw: Int)] = []
    private var rawHarmonies: [(beat: Double, barIndex: Int, symbol: ChordSymbol)] = []

    static func parse(data: Data, fallbackTitle: String) throws -> ParsedMusicXMLScore {
        let handler = MusicXMLParser()
        let xml = XMLParser(data: data)
        xml.delegate = handler
        guard xml.parse() else {
            throw MusicXMLParserError.invalidXML
        }
        guard !handler.rawNotes.isEmpty else {
            throw MusicXMLParserError.noNotesFound
        }

        let safeBPM = max(40.0, min(240.0, handler.bpm))
        let secPerBeat = 60.0 / safeBPM
        let keySpec = KeySignatureSpec.from(fifths: handler.keyFifths, isMinor: handler.keyIsMinor)

        var maxEnd = 0.0
        let notes: [ExtractedMidiNote] = handler.rawNotes.map { item in
            let s = max(0, item.startBeat * secPerBeat)
            let d = max(0.08, item.durBeats * secPerBeat)
            maxEnd = max(maxEnd, s + d)
            return ExtractedMidiNote(
                midiPitch: max(21, min(108, item.midi)),
                startTime: s,
                duration: d,
                velocity: item.handRaw == PianoHand.left.rawValue ? 82 : 94,
                handRaw: item.handRaw
            )
        }
        .sorted { $0.startTime < $1.startTime }

        var chords: [AnalyzedChordSegment] = []
        let sortedHarmonies = handler.rawHarmonies.sorted { $0.beat < $1.beat }
        for (idx, h) in sortedHarmonies.enumerated() {
            let start = h.beat * secPerBeat
            let end = (idx + 1 < sortedHarmonies.count)
                ? sortedHarmonies[idx + 1].beat * secPerBeat
                : max(start + secPerBeat * 2, maxEnd)
            chords.append(
                AnalyzedChordSegment(
                    startTime: start,
                    endTime: max(start + 0.4, end),
                    barIndex: max(1, h.barIndex),
                    beatInBar: 1,
                    symbol: h.symbol,
                    confidence: 0.98
                )
            )
        }

        let cleanTitle = handler.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCreator = handler.creator.trimmingCharacters(in: .whitespacesAndNewlines)

        return ParsedMusicXMLScore(
            title: cleanTitle.isEmpty ? fallbackTitle : cleanTitle,
            artist: cleanCreator.isEmpty ? "MusicXML Score" : cleanCreator,
            bpm: safeBPM,
            timeSignatureNumerator: handler.timeSigNum,
            timeSignatureDenominator: handler.timeSigDen,
            keyRoot: keySpec.root,
            keyIsMinor: keySpec.isMinor,
            duration: max(4.0, maxEnd + 0.5),
            notes: notes,
            chords: chords
        )
    }

    // MARK: - XMLParserDelegate

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName
        textBuffer = ""

        switch elementName {
        case "measure":
            measureIndex += 1
            measureStartBeats = maxMeasureBeats
            cursorBeats = measureStartBeats
            lastNoteStartBeats = measureStartBeats
        case "note":
            inNote = true
            isChord = false
            isRest = false
            isGrace = false
            noteStep = ""
            noteAlter = 0
            noteOctave = 4
            noteDurationDivisions = 0
            noteStaff = 0
        case "chord":
            if inNote { isChord = true }
        case "rest":
            if inNote { isRest = true }
        case "grace":
            if inNote { isGrace = true }
        case "backup":
            inBackup = true
            shiftDivisions = 0
        case "forward":
            inForward = true
            shiftDivisions = 0
        case "harmony":
            inHarmony = true
            harmonyRootStep = ""
            harmonyRootAlter = 0
            harmonyKind = ""
            harmonyBassStep = ""
            harmonyBassAlter = 0
        case "sound":
            if let tempoStr = attributeDict["tempo"], let val = Double(tempoStr), val >= 30, val <= 260 {
                bpm = val
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        textBuffer += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let trimmed = textBuffer.trimmingCharacters(in: .whitespacesAndNewlines)

        switch elementName {
        case "work-title", "movement-title":
            if title.isEmpty && !trimmed.isEmpty { title = trimmed }
        case "creator":
            if creator.isEmpty && !trimmed.isEmpty { creator = trimmed }
        case "divisions":
            if let d = Double(trimmed), d > 0 { divisions = d }
        case "fifths":
            if let f = Int(trimmed) { keyFifths = f }
        case "mode":
            keyIsMinor = trimmed.lowercased() == "minor"
        case "beats":
            if let n = Int(trimmed), n >= 1, n <= 12 { timeSigNum = n }
        case "beat-type":
            if let d = Int(trimmed), [2, 4, 8, 16].contains(d) { timeSigDen = d }
        case "per-minute":
            if let val = Double(trimmed), val >= 30, val <= 260 { bpm = val }
        case "step":
            if inNote { noteStep = trimmed.uppercased() }
        case "alter":
            if inNote, let a = Int(trimmed) { noteAlter = a }
        case "octave":
            if inNote, let o = Int(trimmed) { noteOctave = o }
        case "duration":
            let val = Double(trimmed) ?? 0
            if inNote { noteDurationDivisions = val }
            else if inBackup || inForward { shiftDivisions = val }
        case "staff":
            if inNote, let st = Int(trimmed) { noteStaff = st }
        case "root-step":
            if inHarmony { harmonyRootStep = trimmed.uppercased() }
        case "root-alter":
            if inHarmony, let a = Int(trimmed) { harmonyRootAlter = a }
        case "kind":
            if inHarmony { harmonyKind = trimmed.lowercased() }
        case "bass-step":
            if inHarmony { harmonyBassStep = trimmed.uppercased() }
        case "bass-alter":
            if inHarmony, let a = Int(trimmed) { harmonyBassAlter = a }
        case "backup":
            let delta = shiftDivisions / max(1.0, divisions)
            cursorBeats = max(measureStartBeats, cursorBeats - delta)
            inBackup = false
        case "forward":
            let delta = shiftDivisions / max(1.0, divisions)
            cursorBeats += delta
            maxMeasureBeats = max(maxMeasureBeats, cursorBeats)
            inForward = false
        case "note":
            if !isGrace {
                let durBeats = noteDurationDivisions / max(1.0, divisions)
                let startBeat = isChord ? lastNoteStartBeats : cursorBeats
                if !isRest, let midi = stepToMidi(step: noteStep, alter: noteAlter, octave: noteOctave) {
                    let handRaw: Int = switch noteStaff {
                    case 1: PianoHand.right.rawValue
                    case 2: PianoHand.left.rawValue
                    default: PianoHand.auto.rawValue
                    }
                    rawNotes.append((midi, startBeat, max(0.125, durBeats), handRaw))
                }
                if !isChord {
                    lastNoteStartBeats = cursorBeats
                    cursorBeats += durBeats
                    maxMeasureBeats = max(maxMeasureBeats, cursorBeats)
                }
            }
            inNote = false
        case "harmony":
            if let rootPC = stepToPitchClass(step: harmonyRootStep, alter: harmonyRootAlter) {
                let quality = parseMusicXMLQuality(harmonyKind)
                let bassPC = harmonyBassStep.isEmpty ? nil : stepToPitchClass(step: harmonyBassStep, alter: harmonyBassAlter)
                let sym = ChordSymbol(root: rootPC, quality: quality, bass: bassPC == rootPC ? nil : bassPC)
                rawHarmonies.append((cursorBeats, measureIndex, sym))
            }
            inHarmony = false
        default:
            break
        }
        textBuffer = ""
    }

    private func stepToMidi(step: String, alter: Int, octave: Int) -> Int? {
        let base: Int
        switch step {
        case "C": base = 0
        case "D": base = 2
        case "E": base = 4
        case "F": base = 5
        case "G": base = 7
        case "A": base = 9
        case "B": base = 11
        default: return nil
        }
        return (octave + 1) * 12 + base + alter
    }

    private func stepToPitchClass(step: String, alter: Int) -> PitchClass? {
        let base: Int
        switch step {
        case "C": base = 0
        case "D": base = 2
        case "E": base = 4
        case "F": base = 5
        case "G": base = 7
        case "A": base = 9
        case "B": base = 11
        default: return nil
        }
        return PitchClass(rawValue: ((base + alter) % 12 + 12) % 12)
    }

    private func parseMusicXMLQuality(_ kind: String) -> ChordQuality {
        switch kind {
        case "minor": return .minor
        case "dominant": return .dominant7
        case "major-seventh": return .major7
        case "minor-seventh": return .minor7
        case "diminished": return .diminished
        case "diminished-seventh": return .diminished7
        case "half-diminished": return .halfDiminished7
        case "augmented": return .augmented
        case "suspended-second": return .sus2
        case "suspended-fourth": return .sus4
        case "major-sixth": return .sixth
        case "minor-sixth": return .minorSixth
        case "dominant-ninth": return .dominant9
        case "major-ninth": return .major9
        case "minor-ninth": return .minor9
        default: return .major
        }
    }
}
