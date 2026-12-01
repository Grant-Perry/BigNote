//
//  ChordQuality.swift
//  BigNote
//

import Foundation

nonisolated enum ChordQuality: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case major = ""
    case minor = "m"
    case diminished = "dim"
    case augmented = "aug"
    case sus2 = "sus2"
    case sus4 = "sus4"
    case power5 = "5"
    case sixth = "6"
    case minorSixth = "m6"
    case dominant7 = "7"
    case major7 = "maj7"
    case minor7 = "m7"
    case minorMajor7 = "mMaj7"
    case diminished7 = "dim7"
    case halfDiminished7 = "m7b5"
    case add9 = "add9"
    case minorAdd9 = "madd9"
    case dominant9 = "9"
    case major9 = "maj9"
    case minor9 = "m9"
    case dominant11 = "11"
    case minor11 = "m11"
    case dominant13 = "13"
    case major13 = "maj13"
    case sevenSus4 = "7sus4"
    case sevenSharp9 = "7#9"
    case sevenFlat9 = "7b9"
    case sevenSharp5 = "7#5"
    case sevenFlat5 = "7b5"

    var id: String { rawValue }

    var displaySuffix: String { rawValue }

    var readableName: String {
        switch self {
        case .major: "Major"
        case .minor: "Minor"
        case .diminished: "Diminished"
        case .augmented: "Augmented"
        case .sus2: "Sus2"
        case .sus4: "Sus4"
        case .power5: "Power (5)"
        case .sixth: "Major 6th"
        case .minorSixth: "Minor 6th"
        case .dominant7: "Dominant 7th"
        case .major7: "Major 7th"
        case .minor7: "Minor 7th"
        case .minorMajor7: "Minor-Major 7th"
        case .diminished7: "Diminished 7th"
        case .halfDiminished7: "Half-Diminished (m7b5)"
        case .add9: "Add 9"
        case .minorAdd9: "Minor Add 9"
        case .dominant9: "Dominant 9th"
        case .major9: "Major 9th"
        case .minor9: "Minor 9th"
        case .dominant11: "Dominant 11th"
        case .minor11: "Minor 11th"
        case .dominant13: "Dominant 13th"
        case .major13: "Major 13th"
        case .sevenSus4: "7sus4"
        case .sevenSharp9: "7#9"
        case .sevenFlat9: "7b9"
        case .sevenSharp5: "7#5"
        case .sevenFlat5: "7b5"
        }
    }

    /// Semitone intervals relative to root (0...11 pitch classes; extensions wrap mod 12 for chroma).
    var intervals: [Int] {
        switch self {
        case .major: [0, 4, 7]
        case .minor: [0, 3, 7]
        case .diminished: [0, 3, 6]
        case .augmented: [0, 4, 8]
        case .sus2: [0, 2, 7]
        case .sus4: [0, 5, 7]
        case .power5: [0, 7]
        case .sixth: [0, 4, 7, 9]
        case .minorSixth: [0, 3, 7, 9]
        case .dominant7: [0, 4, 7, 10]
        case .major7: [0, 4, 7, 11]
        case .minor7: [0, 3, 7, 10]
        case .minorMajor7: [0, 3, 7, 11]
        case .diminished7: [0, 3, 6, 9]
        case .halfDiminished7: [0, 3, 6, 10]
        case .add9: [0, 4, 7, 14]
        case .minorAdd9: [0, 3, 7, 14]
        case .dominant9: [0, 4, 7, 10, 14]
        case .major9: [0, 4, 7, 11, 14]
        case .minor9: [0, 3, 7, 10, 14]
        case .dominant11: [0, 4, 7, 10, 14, 17]
        case .minor11: [0, 3, 7, 10, 14, 17]
        case .dominant13: [0, 4, 7, 10, 14, 21]
        case .major13: [0, 4, 7, 11, 14, 21]
        case .sevenSus4: [0, 5, 7, 10]
        case .sevenSharp9: [0, 4, 7, 10, 15]
        case .sevenFlat9: [0, 4, 7, 10, 13]
        case .sevenSharp5: [0, 4, 8, 10]
        case .sevenFlat5: [0, 4, 6, 10]
        }
    }

    /// Essential intervals that must be present in reduced guitar/ukulele voicings.
    var essentialPitchClasses: Set<Int> {
        switch self {
        case .major: [0, 4, 7]
        case .minor: [0, 3, 7]
        case .diminished: [0, 3, 6]
        case .augmented: [0, 4, 8]
        case .sus2: [0, 2, 7]
        case .sus4: [0, 5, 7]
        case .power5: [0, 7]
        case .sixth: [0, 4, 9]
        case .minorSixth: [0, 3, 9]
        case .dominant7: [0, 4, 10]
        case .major7: [0, 4, 11]
        case .minor7: [0, 3, 10]
        case .minorMajor7: [0, 3, 11]
        case .diminished7: [0, 3, 6, 9]
        case .halfDiminished7: [0, 3, 6, 10]
        case .add9: [0, 4, 2]
        case .minorAdd9: [0, 3, 2]
        case .dominant9: [0, 4, 10, 2]
        case .major9: [0, 4, 11, 2]
        case .minor9: [0, 3, 10, 2]
        case .dominant11: [0, 10, 5]
        case .minor11: [0, 3, 10, 5]
        case .dominant13: [0, 4, 10, 9]
        case .major13: [0, 4, 11, 9]
        case .sevenSus4: [0, 5, 10]
        case .sevenSharp9: [0, 4, 10, 3]
        case .sevenFlat9: [0, 4, 10, 1]
        case .sevenSharp5: [0, 4, 8, 10]
        case .sevenFlat5: [0, 4, 6, 10]
        }
    }

    /// Complexity penalty so simpler triads win unless extensions genuinely have spectral energy.
    var detectionBias: Float {
        switch self {
        case .major, .minor: 0.0
        case .dominant7, .major7, .minor7, .sus2, .sus4: 0.045
        case .diminished, .augmented, .power5, .sixth, .minorSixth, .add9: 0.07
        case .halfDiminished7, .diminished7, .dominant9, .major9, .minor9, .sevenSus4: 0.095
        default: 0.12
        }
    }

    var isMinorFamily: Bool {
        switch self {
        case .minor, .minorSixth, .minor7, .minorMajor7, .minorAdd9, .minor9, .minor11, .diminished, .diminished7, .halfDiminished7:
            return true
        default:
            return false
        }
    }

    static var basicDetectionSet: [ChordQuality] {
        [.major, .minor, .dominant7, .major7, .minor7, .sus4, .sus2, .diminished, .augmented]
    }

    static var extendedDetectionSet: [ChordQuality] {
        [
            .major, .minor, .dominant7, .major7, .minor7, .sus4, .sus2,
            .diminished, .augmented, .sixth, .minorSixth, .halfDiminished7,
            .diminished7, .add9, .dominant9, .major9, .minor9, .sevenSus4, .power5
        ]
    }

    static func parse(suffix: String) -> ChordQuality {
        let cleaned = suffix.trimmingCharacters(in: .whitespaces)
        if cleaned.isEmpty || cleaned.lowercased() == "maj" { return .major }
        if let exact = ChordQuality(rawValue: cleaned) { return exact }
        switch cleaned.lowercased() {
        case "min", "-": return .minor
        case "min7", "-7": return .minor7
        case "maj7", "△7", "Δ7", "M7": return .major7
        case "ø", "ø7", "min7b5": return .halfDiminished7
        case "°", "o", "o7": return .diminished7
        case "+", "+5": return .augmented
        case "sus": return .sus4
        case "min9", "-9": return .minor9
        case "min6", "-6": return .minorSixth
        default: return .major
        }
    }
}
