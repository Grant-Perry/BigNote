//
//  PitchClass.swift
//  BigNote
//

import Foundation

nonisolated enum PitchClass: Int, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case c = 0
    case cSharp = 1
    case d = 2
    case dSharp = 3
    case e = 4
    case f = 5
    case fSharp = 6
    case g = 7
    case gSharp = 8
    case a = 9
    case aSharp = 10
    case b = 11

    var id: Int { rawValue }

    var sharpName: String {
        switch self {
        case .c: "C"
        case .cSharp: "C#"
        case .d: "D"
        case .dSharp: "D#"
        case .e: "E"
        case .f: "F"
        case .fSharp: "F#"
        case .g: "G"
        case .gSharp: "G#"
        case .a: "A"
        case .aSharp: "A#"
        case .b: "B"
        }
    }

    var flatName: String {
        switch self {
        case .c: "C"
        case .cSharp: "Db"
        case .d: "D"
        case .dSharp: "Eb"
        case .e: "E"
        case .f: "F"
        case .fSharp: "Gb"
        case .g: "G"
        case .gSharp: "Ab"
        case .a: "A"
        case .aSharp: "Bb"
        case .b: "B"
        }
    }

    func displayName(preferFlats: Bool = false) -> String {
        preferFlats ? flatName : sharpName
    }

    func transposed(by semitones: Int) -> PitchClass {
        let wrapped = ((rawValue + semitones) % 12 + 12) % 12
        return PitchClass(rawValue: wrapped) ?? .c
    }

    func interval(to other: PitchClass) -> Int {
        ((other.rawValue - rawValue) % 12 + 12) % 12
    }

    static func from(midiNote: Int) -> PitchClass {
        let wrapped = ((midiNote % 12) + 12) % 12
        return PitchClass(rawValue: wrapped) ?? .c
    }

    static func parsePrefix(from raw: String) -> (PitchClass, Substring)? {
        guard let first = raw.first else { return nil }
        let base: PitchClass
        switch first.uppercased() {
        case "C": base = .c
        case "D": base = .d
        case "E": base = .e
        case "F": base = .f
        case "G": base = .g
        case "A": base = .a
        case "B": base = .b
        default: return nil
        }

        var idx = raw.index(after: raw.startIndex)
        var offset = 0
        if idx < raw.endIndex {
            let accidental = raw[idx]
            if accidental == "#" || accidental == "♯" {
                offset = 1
                idx = raw.index(after: idx)
            } else if accidental == "b" || accidental == "♭" {
                offset = -1
                idx = raw.index(after: idx)
            }
        }
        return (base.transposed(by: offset), raw[idx...])
    }
}
