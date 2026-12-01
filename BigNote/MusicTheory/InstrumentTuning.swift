//
//  InstrumentTuning.swift
//  BigNote
//

import Foundation

nonisolated struct InstrumentTuning: Codable, Hashable, Sendable, Identifiable {
    let id: String
    let name: String
    let instrument: InstrumentType
    /// Open string MIDI notes ordered lowest-position to highest-position string (e.g., E2 A2 D3 G3 B3 E4).
    let openMidiNotes: [Int]

    var stringLabels: [String] {
        openMidiNotes.map { PitchClass.from(midiNote: $0).sharpName }
    }

    static let guitarStandard = InstrumentTuning(
        id: "guitar-std",
        name: "Standard (EADGBE)",
        instrument: .guitar,
        openMidiNotes: [40, 45, 50, 55, 59, 64]
    )

    static let guitarDropD = InstrumentTuning(
        id: "guitar-drop-d",
        name: "Drop D (DADGBE)",
        instrument: .guitar,
        openMidiNotes: [38, 45, 50, 55, 59, 64]
    )

    static let guitarDADGAD = InstrumentTuning(
        id: "guitar-dadgad",
        name: "DADGAD",
        instrument: .guitar,
        openMidiNotes: [38, 45, 50, 55, 57, 62]
    )

    static let guitarOpenG = InstrumentTuning(
        id: "guitar-open-g",
        name: "Open G (DGDGBD)",
        instrument: .guitar,
        openMidiNotes: [38, 43, 50, 55, 59, 62]
    )

    static let guitarOpenD = InstrumentTuning(
        id: "guitar-open-d",
        name: "Open D (DADF#AD)",
        instrument: .guitar,
        openMidiNotes: [38, 45, 50, 54, 57, 62]
    )

    static let guitarHalfStepDown = InstrumentTuning(
        id: "guitar-eb",
        name: "Eb Standard",
        instrument: .guitar,
        openMidiNotes: [39, 44, 49, 54, 58, 63]
    )

    static let ukuleleStandard = InstrumentTuning(
        id: "uke-std",
        name: "Standard (GCEA)",
        instrument: .ukulele,
        openMidiNotes: [67, 60, 64, 69]
    )

    static let ukuleleLowG = InstrumentTuning(
        id: "uke-low-g",
        name: "Low G (gCEA)",
        instrument: .ukulele,
        openMidiNotes: [55, 60, 64, 69]
    )

    static let ukuleleBaritone = InstrumentTuning(
        id: "uke-baritone",
        name: "Baritone (DGBE)",
        instrument: .ukulele,
        openMidiNotes: [50, 55, 59, 64]
    )

    static let bassStandard = InstrumentTuning(
        id: "bass-std",
        name: "4-String (EADG)",
        instrument: .bass,
        openMidiNotes: [28, 33, 38, 43]
    )

    static let bassDropD = InstrumentTuning(
        id: "bass-drop-d",
        name: "Drop D (DADG)",
        instrument: .bass,
        openMidiNotes: [26, 33, 38, 43]
    )

    static let mandolinStandard = InstrumentTuning(
        id: "mandolin-std",
        name: "Standard (GDAE)",
        instrument: .mandolin,
        openMidiNotes: [55, 62, 69, 76]
    )

    static let banjoOpenG = InstrumentTuning(
        id: "banjo-open-g",
        name: "Open G (gDGBD)",
        instrument: .banjo,
        openMidiNotes: [67, 50, 55, 59, 62]
    )

    static let banjoDoubleC = InstrumentTuning(
        id: "banjo-double-c",
        name: "Double C (gCGCD)",
        instrument: .banjo,
        openMidiNotes: [67, 48, 55, 60, 62]
    )

    static let pianoStandard = InstrumentTuning(
        id: "piano-std",
        name: "Concert Pitch (A440)",
        instrument: .piano,
        openMidiNotes: []
    )

    static func presets(for instrument: InstrumentType) -> [InstrumentTuning] {
        switch instrument {
        case .guitar:
            [.guitarStandard, .guitarDropD, .guitarHalfStepDown, .guitarDADGAD, .guitarOpenG, .guitarOpenD]
        case .ukulele:
            [.ukuleleStandard, .ukuleleLowG, .ukuleleBaritone]
        case .bass:
            [.bassStandard, .bassDropD]
        case .mandolin:
            [.mandolinStandard]
        case .banjo:
            [.banjoOpenG, .banjoDoubleC]
        case .piano:
            [.pianoStandard]
        }
    }
}
