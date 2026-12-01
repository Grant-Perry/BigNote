//
//  MidiFileWriter.swift
//  BigNote
//

import Foundation

nonisolated enum MidiFileWriter {
    /// Generates a valid Standard MIDI File (SMF Format 0) with tempo meta-event and polyphonic notes.
    static func makeMidiData(
        notes: [ExtractedMidiNote],
        bpm: Double,
        trackName: String
    ) -> Data {
        let ticksPerQuarter: UInt16 = 480
        let safeBPM = max(40.0, min(240.0, bpm))
        let microsecondsPerQuarter = UInt32((60_000_000.0 / safeBPM).rounded())
        let ticksPerSecond = Double(ticksPerQuarter) * (safeBPM / 60.0)

        struct RawEvent {
            let tick: UInt32
            let order: Int
            let bytes: [UInt8]
        }

        var events: [RawEvent] = []

        // Track name meta-event.
        let nameBytes = Array(trackName.utf8.prefix(60))
        events.append(RawEvent(tick: 0, order: 0, bytes: [0xFF, 0x03, UInt8(nameBytes.count)] + nameBytes))

        // Set Tempo meta-event.
        let t1 = UInt8((microsecondsPerQuarter >> 16) & 0xFF)
        let t2 = UInt8((microsecondsPerQuarter >> 8) & 0xFF)
        let t3 = UInt8(microsecondsPerQuarter & 0xFF)
        events.append(RawEvent(tick: 0, order: 1, bytes: [0xFF, 0x51, 0x03, t1, t2, t3]))

        // Acoustic Grand Piano program change on Channel 0.
        events.append(RawEvent(tick: 0, order: 2, bytes: [0xC0, 0x00]))

        for note in notes {
            let pitch = UInt8(max(0, min(127, note.midiPitch)))
            let vel = UInt8(max(1, min(127, note.velocity)))
            let startTick = UInt32(max(0, (note.startTime * ticksPerSecond).rounded()))
            let endTick = UInt32(max(Double(startTick + 12), ((note.startTime + note.duration) * ticksPerSecond).rounded()))

            events.append(RawEvent(tick: startTick, order: 4, bytes: [0x90, pitch, vel]))
            events.append(RawEvent(tick: endTick, order: 3, bytes: [0x80, pitch, 0x00]))
        }

        events.sort {
            if $0.tick != $1.tick { return $0.tick < $1.tick }
            return $0.order < $1.order
        }

        var trackData = Data()
        var previousTick: UInt32 = 0
        for event in events {
            let delta = event.tick >= previousTick ? (event.tick - previousTick) : 0
            previousTick = event.tick
            trackData.append(contentsOf: encodeVLQ(delta))
            trackData.append(contentsOf: event.bytes)
        }

        // End of Track meta-event.
        trackData.append(contentsOf: [0x00, 0xFF, 0x2F, 0x00])

        var file = Data()
        // MThd header: format 0, 1 track, ticksPerQuarter.
        file.append(contentsOf: [0x4D, 0x54, 0x68, 0x64]) // "MThd"
        file.append(contentsOf: bigEndianUInt32(6))
        file.append(contentsOf: bigEndianUInt16(0))
        file.append(contentsOf: bigEndianUInt16(1))
        file.append(contentsOf: bigEndianUInt16(ticksPerQuarter))

        // MTrk chunk.
        file.append(contentsOf: [0x4D, 0x54, 0x72, 0x6B]) // "MTrk"
        file.append(contentsOf: bigEndianUInt32(UInt32(trackData.count)))
        file.append(trackData)
        return file
    }

    private static func encodeVLQ(_ value: UInt32) -> [UInt8] {
        var v = value
        var bytes: [UInt8] = [UInt8(v & 0x7F)]
        v >>= 7
        while v > 0 {
            bytes.insert(UInt8((v & 0x7F) | 0x80), at: 0)
            v >>= 7
        }
        return bytes
    }

    private static func bigEndianUInt32(_ value: UInt32) -> [UInt8] {
        [
            UInt8((value >> 24) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8(value & 0xFF)
        ]
    }

    private static func bigEndianUInt16(_ value: UInt16) -> [UInt8] {
        [
            UInt8((value >> 8) & 0xFF),
            UInt8(value & 0xFF)
        ]
    }
}
