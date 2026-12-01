//
//  BeatMarker.swift
//  BigNote
//

import Foundation
import SwiftData

@Model
final class BeatMarker {
    var id: UUID
    var timestamp: Double
    var barIndex: Int
    var beatInBar: Int
    var isDownbeat: Bool
    var song: Song?

    init(
        id: UUID = UUID(),
        timestamp: Double,
        barIndex: Int,
        beatInBar: Int,
        isDownbeat: Bool
    ) {
        self.id = id
        self.timestamp = timestamp
        self.barIndex = barIndex
        self.beatInBar = beatInBar
        self.isDownbeat = isDownbeat
    }
}
