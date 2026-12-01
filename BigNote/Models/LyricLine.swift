//
//  LyricLine.swift
//  BigNote
//

import Foundation
import SwiftData

@Model
final class LyricLine {
    var id: UUID
    var startTime: Double
    var endTime: Double
    var text: String
    var languageCode: String
    var song: Song?

    init(
        id: UUID = UUID(),
        startTime: Double,
        endTime: Double,
        text: String,
        languageCode: String = "en-US"
    ) {
        self.id = id
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
        self.languageCode = languageCode
    }
}
