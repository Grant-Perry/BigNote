//
//  StemMixerState.swift
//  BigNote
//

import Foundation

nonisolated enum StemKind: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case vocals
    case drums
    case bass
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .vocals: "Vocals"
        case .drums: "Drums"
        case .bass: "Bass"
        case .other: "Other"
        }
    }

    var systemImage: String {
        switch self {
        case .vocals: "mic.fill"
        case .drums: "drum.fill"
        case .bass: "waveform.path.ecg"
        case .other: "guitars.fill"
        }
    }
}

nonisolated struct StemChannelState: Codable, Hashable, Sendable {
    var volume: Float = 1.0
    var isMuted: Bool = false
    var isSolo: Bool = false
}

nonisolated struct StemMixerState: Codable, Hashable, Sendable {
    var vocals = StemChannelState()
    var drums = StemChannelState()
    var bass = StemChannelState()
    var other = StemChannelState()

    subscript(kind: StemKind) -> StemChannelState {
        get {
            switch kind {
            case .vocals: vocals
            case .drums: drums
            case .bass: bass
            case .other: other
            }
        }
        set {
            switch kind {
            case .vocals: vocals = newValue
            case .drums: drums = newValue
            case .bass: bass = newValue
            case .other: other = newValue
            }
        }
    }

    var anySolo: Bool {
        vocals.isSolo || drums.isSolo || bass.isSolo || other.isSolo
    }

    func effectiveGain(for kind: StemKind) -> Float {
        let ch = self[kind]
        if ch.isMuted { return 0 }
        if anySolo && !ch.isSolo { return 0 }
        return ch.volume
    }

    mutating func reset() {
        vocals = StemChannelState()
        drums = StemChannelState()
        bass = StemChannelState()
        other = StemChannelState()
    }
}
