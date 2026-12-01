//
//  ChordVoicing.swift
//  BigNote
//

import Foundation

nonisolated struct FretVoicing: Codable, Hashable, Sendable, Identifiable {
    var id: String { frets.map(String.init).joined(separator: ",") }

    /// Fret per string (`-1` = muted, `0` = open, `1...15` = fret number).
    let frets: [Int]
    /// Suggested finger per string (`0` = open/muted, `1...4` = index..pinky).
    let fingers: [Int]
    /// First visible fret on the diagram (`1` when showing the nut/capo).
    let baseFret: Int
    /// Optional barre fret + string index span (`fromString...toString`).
    let barreFret: Int?
    let barreFromString: Int?
    let barreToString: Int?
    /// Human-readable position tag (e.g., "Open", "5th Fret", "Barre").
    let positionLabel: String
    /// Higher score = easier / more idiomatic voicing.
    let playabilityScore: Double
    /// Actual sounding MIDI notes for auditioning.
    let midiNotes: [Int]
}

nonisolated struct PianoVoicing: Codable, Hashable, Sendable, Identifiable {
    var id: String { "\(label)-\(midiNotes.map(String.init).joined(separator: ","))" }
    let label: String
    let midiNotes: [Int]
    let rootMidiNote: Int
}
