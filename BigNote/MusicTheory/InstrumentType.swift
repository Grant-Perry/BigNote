//
//  InstrumentType.swift
//  BigNote
//

import Foundation

nonisolated enum InstrumentType: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case guitar
    case piano
    case ukulele
    case bass
    case mandolin
    case banjo

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .guitar: "Guitar"
        case .piano: "Piano"
        case .ukulele: "Ukulele"
        case .bass: "Bass"
        case .mandolin: "Mandolin"
        case .banjo: "Banjo"
        }
    }

    var systemImage: String {
        switch self {
        case .guitar: "guitars.fill"
        case .piano: "pianokeys"
        case .ukulele: "guitars"
        case .bass: "music.note"
        case .mandolin: "music.quarternote.3"
        case .banjo: "circle.grid.cross.fill"
        }
    }

    var isFretted: Bool {
        self != .piano
    }

    var supportsCapo: Bool {
        switch self {
        case .guitar, .ukulele, .mandolin, .banjo: true
        case .piano, .bass: false
        }
    }

    var availableTunings: [InstrumentTuning] {
        InstrumentTuning.presets(for: self)
    }

    var defaultTuning: InstrumentTuning {
        availableTunings.first ?? InstrumentTuning.guitarStandard
    }
}
