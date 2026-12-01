//
//  MusicXMLWriter.swift
//  BigNote
//

import Foundation

nonisolated enum MusicXMLWriter {
    /// Generates a valid MusicXML 4.0 two-staff Piano score (.musicxml) ready for MuseScore, Sibelius, Dorico & Piano Ink.
    static func makeMusicXMLData(for score: QuantizedPianoScore) -> Data {
        let divisions = 4 // 4 divisions per quarter note = 16th-note precision
        let measureSixteenths = max(4, Int((Double(score.timeSignatureNumerator) * (4.0 / Double(score.timeSignatureDenominator)) * 4.0).rounded()))

        var lines: [String] = []
        lines.append(#"<?xml version="1.0" encoding="UTF-8"?>"#)
        lines.append(#"<!DOCTYPE score-partwise PUBLIC "-//Recordare//DTD MusicXML 4.0 Partwise//EN" "http://www.musicxml.org/dtds/partwise.dtd">"#)
        lines.append(#"<score-partwise version="4.0">"#)
        lines.append("  <work>")
        lines.append("    <work-title>\(xmlEscape(score.title))</work-title>")
        lines.append("  </work>")
        lines.append("  <identification>")
        lines.append(#"    <creator type="composer">\#(xmlEscape(score.artist))</creator>"#)
        lines.append("    <encoding><software>BigNote Piano Ink Studio</software></encoding>")
        lines.append("  </identification>")
        lines.append("  <part-list>")
        lines.append(#"    <score-part id="P1">"#)
        lines.append("      <part-name>Piano</part-name>")
        lines.append(#"      <score-instrument id="P1-I1"><instrument-name>Acoustic Grand Piano</instrument-name></score-instrument>"#)
        lines.append(#"      <midi-instrument id="P1-I1"><midi-channel>1</midi-channel><midi-program>1</midi-program></midi-instrument>"#)
        lines.append("    </score-part>")
        lines.append("  </part-list>")
        lines.append(#"  <part id="P1">"#)

        for measure in score.measures {
            lines.append(#"    <measure number="\#(measure.measureNumber)">"#)

            if measure.measureNumber == 1 {
                lines.append("      <attributes>")
                lines.append("        <divisions>\(divisions)</divisions>")
                lines.append("        <key>")
                lines.append("          <fifths>\(score.keySpec.fifths)</fifths>")
                lines.append("          <mode>\(score.keySpec.isMinor ? "minor" : "major")</mode>")
                lines.append("        </key>")
                lines.append("        <time>")
                lines.append("          <beats>\(score.timeSignatureNumerator)</beats>")
                lines.append("          <beat-type>\(score.timeSignatureDenominator)</beat-type>")
                lines.append("        </time>")
                lines.append("        <staves>2</staves>")
                lines.append(#"        <clef number="1"><sign>G</sign><line>2</line></clef>"#)
                lines.append(#"        <clef number="2"><sign>F</sign><line>4</line></clef>"#)
                lines.append("      </attributes>")
                lines.append(#"      <direction placement="above">"#)
                lines.append("        <direction-type><metronome><beat-unit>quarter</beat-unit><per-minute>\(Int(score.bpm.rounded()))</per-minute></metronome></direction-type>")
                lines.append(#"        <sound tempo="\#(Int(score.bpm.rounded()))"/>"#)
                lines.append("      </direction>")
            }

            // Emit harmonic chord symbols at start of measure.
            for chord in measure.chords {
                lines.append(contentsOf: harmonyXML(for: chord.symbol))
            }

            // Staff 1: Right Hand (Treble)
            let trebleTotal = emitStaffEvents(measure.trebleEvents, staff: 1, voice: 1, into: &lines)

            // Backup to start of measure before emitting Staff 2 (Bass)
            let backupDur = max(measureSixteenths, trebleTotal)
            lines.append("      <backup><duration>\(backupDur)</duration></backup>")

            // Staff 2: Left Hand (Bass)
            _ = emitStaffEvents(measure.bassEvents, staff: 2, voice: 2, into: &lines)

            lines.append("    </measure>")
        }

        lines.append("  </part>")
        lines.append("</score-partwise>")
        return Data(lines.joined(separator: "\n").utf8)
    }

    private static func emitStaffEvents(
        _ events: [ScoreEvent],
        staff: Int,
        voice: Int,
        into lines: inout [String]
    ) -> Int {
        var totalDivs = 0
        for ev in events {
            let divs = max(1, Int((ev.durationBeats * 4.0).rounded()))
            totalDivs += divs
            if ev.isRest {
                lines.append("      <note>")
                lines.append("        <rest/>")
                lines.append("        <duration>\(divs)</duration>")
                lines.append("        <voice>\(voice)</voice>")
                lines.append("        <type>\(ev.value.musicXMLType)</type>")
                if ev.isDotted { lines.append("        <dot/>") }
                lines.append("        <staff>\(staff)</staff>")
                lines.append("      </note>")
            } else {
                for (noteIdx, note) in ev.notes.enumerated() {
                    lines.append("      <note>")
                    if noteIdx > 0 { lines.append("        <chord/>") }
                    lines.append("        <pitch>")
                    lines.append("          <step>\(note.stepLetter)</step>")
                    if note.alter != 0 {
                        lines.append("          <alter>\(note.alter)</alter>")
                    }
                    lines.append("          <octave>\(note.octave)</octave>")
                    lines.append("        </pitch>")
                    lines.append("        <duration>\(divs)</duration>")
                    lines.append("        <voice>\(voice)</voice>")
                    lines.append("        <type>\(ev.value.musicXMLType)</type>")
                    if ev.isDotted { lines.append("        <dot/>") }
                    lines.append("        <staff>\(staff)</staff>")
                    lines.append("      </note>")
                }
            }
        }
        return totalDivs
    }

    private static func harmonyXML(for chord: ChordSymbol) -> [String] {
        let (rootStep, rootAlter) = pitchClassToXMLStep(chord.root)
        let kind: String
        switch chord.quality {
        case .major: kind = "major"
        case .minor: kind = "minor"
        case .dominant7: kind = "dominant"
        case .major7: kind = "major-seventh"
        case .minor7: kind = "minor-seventh"
        case .diminished: kind = "diminished"
        case .diminished7: kind = "diminished-seventh"
        case .halfDiminished7: kind = "half-diminished"
        case .augmented, .sevenSharp5: kind = "augmented"
        case .sus2: kind = "suspended-second"
        case .sus4, .sevenSus4: kind = "suspended-fourth"
        case .sixth: kind = "major-sixth"
        case .minorSixth: kind = "minor-sixth"
        case .dominant9: kind = "dominant-ninth"
        case .major9: kind = "major-ninth"
        case .minor9: kind = "minor-ninth"
        default: kind = "major"
        }

        var out: [String] = []
        out.append("      <harmony>")
        out.append("        <root><root-step>\(rootStep)</root-step>\(rootAlter != 0 ? "<root-alter>\(rootAlter)</root-alter>" : "")</root>")
        out.append("        <kind>\(kind)</kind>")
        if let bass = chord.bass, bass != chord.root {
            let (bStep, bAlter) = pitchClassToXMLStep(bass)
            out.append("        <bass><bass-step>\(bStep)</bass-step>\(bAlter != 0 ? "<bass-alter>\(bAlter)</bass-alter>" : "")</bass>")
        }
        out.append("      </harmony>")
        return out
    }

    private static func pitchClassToXMLStep(_ pc: PitchClass) -> (String, Int) {
        switch pc {
        case .c: ("C", 0)
        case .cSharp: ("C", 1)
        case .d: ("D", 0)
        case .dSharp: ("E", -1)
        case .e: ("E", 0)
        case .f: ("F", 0)
        case .fSharp: ("F", 1)
        case .g: ("G", 0)
        case .gSharp: ("A", -1)
        case .a: ("A", 0)
        case .aSharp: ("B", -1)
        case .b: ("B", 0)
        }
    }

    private static func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
