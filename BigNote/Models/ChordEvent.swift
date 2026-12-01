//
//  ChordEvent.swift
//  BigNote
//

import Foundation
import SwiftData

@Model
final class ChordEvent {
    var id: UUID
    var startTime: Double
    var endTime: Double
    var barIndex: Int
    var beatInBar: Int
    var rootRaw: Int
    var qualityRaw: String
    var bassRaw: Int?
    var confidence: Double
    var isUserEdited: Bool
    var song: Song?

    init(
        id: UUID = UUID(),
        startTime: Double,
        endTime: Double,
        barIndex: Int,
        beatInBar: Int = 1,
        symbol: ChordSymbol,
        confidence: Double = 0.9,
        isUserEdited: Bool = false
    ) {
        self.id = id
        self.startTime = startTime
        self.endTime = endTime
        self.barIndex = barIndex
        self.beatInBar = beatInBar
        self.rootRaw = symbol.root.rawValue
        self.qualityRaw = symbol.quality.rawValue
        self.bassRaw = symbol.bass?.rawValue
        self.confidence = confidence
        self.isUserEdited = isUserEdited
    }

    var symbol: ChordSymbol {
        get {
            let root = PitchClass(rawValue: rootRaw) ?? .c
            let quality = ChordQuality(rawValue: qualityRaw) ?? .major
            let bass = bassRaw.flatMap(PitchClass.init(rawValue:))
            return ChordSymbol(root: root, quality: quality, bass: bass)
        }
        set {
            rootRaw = newValue.root.rawValue
            qualityRaw = newValue.quality.rawValue
            bassRaw = newValue.bass?.rawValue
        }
    }
}
