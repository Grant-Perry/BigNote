//
//  InstrumentPreferences.swift
//  BigNote
//

import Foundation

nonisolated enum InstrumentPreferences {
    static let storageKey = "bignote.enabledInstruments"
    static let defaultInstrumentKey = "bignote.defaultInstrument"

    /// Default sticky state: Piano ON, all other instruments OFF.
    static let defaultRawValue = InstrumentType.piano.rawValue

    static func enabledInstruments(from rawValue: String) -> [InstrumentType] {
        let rawSet = Set(
            rawValue
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        )
        let ordered = InstrumentType.allCases.filter { rawSet.contains($0.rawValue) }
        return ordered.isEmpty ? [.piano] : ordered
    }

    static func isEnabled(_ instrument: InstrumentType, in rawValue: String) -> Bool {
        enabledInstruments(from: rawValue).contains(instrument)
    }

    /// Toggles an instrument on/off while guaranteeing at least one instrument stays enabled.
    static func toggled(_ instrument: InstrumentType, in rawValue: String) -> String {
        var current = enabledInstruments(from: rawValue)
        if let idx = current.firstIndex(of: instrument) {
            guard current.count > 1 else { return rawValue }
            current.remove(at: idx)
        } else {
            current.append(instrument)
        }
        let ordered = InstrumentType.allCases.filter { current.contains($0) }
        return ordered.map(\.rawValue).joined(separator: ",")
    }
}
