//
//  MidiNoteEvent.swift
//  BigNote
//

import Foundation
import SwiftData

@Model
final class MidiNoteEvent {
    var id: UUID
    var midiPitch: Int
    var startTime: Double
    var duration: Double
    var velocity: Int
    /// 0 = auto split, 1 = right hand (treble), 2 = left hand (bass)
    var handRaw: Int = 0
    var song: Song?

    init(
        id: UUID = UUID(),
        midiPitch: Int,
        startTime: Double,
        duration: Double,
        velocity: Int = 96,
        handRaw: Int = 0
    ) {
        self.id = id
        self.midiPitch = midiPitch
        self.startTime = startTime
        self.duration = duration
        self.velocity = velocity
        self.handRaw = handRaw
    }
}
