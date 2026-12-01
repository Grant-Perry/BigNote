//
//  ChordSymbol.swift
//  BigNote
//

import Foundation

nonisolated struct ChordSymbol: Codable, Hashable, Sendable {
    var root: PitchClass
    var quality: ChordQuality
    var bass: PitchClass?

    var effectiveBass: PitchClass {
        bass ?? root
    }

    var pitchClasses: Set<PitchClass> {
        var set = Set(quality.intervals.map { root.transposed(by: $0) })
        if let bass { set.insert(bass) }
        return set
    }

    func displayName(preferFlats: Bool = false) -> String {
        var result = root.displayName(preferFlats: preferFlats) + quality.displaySuffix
        if let bass, bass != root {
            result += "/\(bass.displayName(preferFlats: preferFlats))"
        }
        return result
    }

    func transposed(by semitones: Int) -> ChordSymbol {
        ChordSymbol(
            root: root.transposed(by: semitones),
            quality: quality,
            bass: bass?.transposed(by: semitones)
        )
    }

    /// Returns the chord shape to finger when a capo is placed at `capoFret`.
    func shapeForCapo(_ capoFret: Int) -> ChordSymbol {
        transposed(by: -capoFret)
    }

    /// MIDI notes around middle C (C3–C5) suitable for audio auditioning & piano display.
    func auditionMidiNotes() -> [Int] {
        var notes: [Int] = []
        let bassMidi = 48 + effectiveBass.rawValue
        notes.append(bassMidi)

        let rootBase = 60 + root.rawValue
        for interval in quality.intervals {
            let candidate = rootBase + interval
            let clamped = candidate > 79 ? candidate - 12 : candidate
            if !notes.contains(clamped) {
                notes.append(clamped)
            }
        }
        return notes.sorted()
    }

    static func parse(_ raw: String) -> ChordSymbol? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.uppercased() != "N" else { return nil }

        let slashParts = trimmed.split(separator: "/", maxSplits: 1)
        let mainPart = String(slashParts[0])
        guard let (root, remainder) = PitchClass.parsePrefix(from: mainPart) else {
            return nil
        }

        let quality = ChordQuality.parse(suffix: String(remainder))
        var bass: PitchClass?
        if slashParts.count == 2,
           let (parsedBass, _) = PitchClass.parsePrefix(from: String(slashParts[1])) {
            bass = parsedBass == root ? nil : parsedBass
        }

        return ChordSymbol(root: root, quality: quality, bass: bass)
    }
}
