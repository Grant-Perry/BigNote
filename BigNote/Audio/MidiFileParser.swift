//
//  MidiFileParser.swift
//  BigNote
//

import Foundation

nonisolated struct ParsedMidiTrack: Identifiable, Sendable, Hashable {
    let id: Int
    let trackIndex: Int
    let name: String
    let notes: [ExtractedMidiNote]
    let minPitch: Int
    let maxPitch: Int
    let suggestedHand: PianoHand

    var noteCount: Int { notes.count }
    var medianPitch: Int {
        guard !notes.isEmpty else { return 60 }
        let sorted = notes.map(\.midiPitch).sorted()
        return sorted[sorted.count / 2]
    }
}

nonisolated struct ParsedMidiFile: Sendable {
    let title: String
    let bpm: Double
    let timeSignatureNumerator: Int
    let timeSignatureDenominator: Int
    let keyRoot: PitchClass
    let keyIsMinor: Bool
    let duration: Double
    let tracks: [ParsedMidiTrack]
}

nonisolated enum MidiParserError: LocalizedError {
    case invalidHeader
    case emptyFile
    case noPlayableNotes

    var errorDescription: String? {
        switch self {
        case .invalidHeader: "This file does not have a valid Standard MIDI (MThd) header."
        case .emptyFile: "The MIDI file is empty."
        case .noPlayableNotes: "No playable musical notes were found in this MIDI file."
        }
    }
}

nonisolated enum MidiFileParser {
    /// Parses a binary Standard MIDI File (SMF Format 0 or 1) into selectable tracks with tempo, key, and time signature.
    static func parse(data: Data, fallbackTitle: String) throws -> ParsedMidiFile {
        let bytes = [UInt8](data)
        guard bytes.count >= 14 else { throw MidiParserError.emptyFile }
        // Verify "MThd"
        guard bytes[0] == 0x4D, bytes[1] == 0x54, bytes[2] == 0x68, bytes[3] == 0x64 else {
            throw MidiParserError.invalidHeader
        }

        let headerLen = readUInt32(bytes, offset: 4)
        let trackCount = Int(readUInt16(bytes, offset: 10))
        let division = readUInt16(bytes, offset: 12)
        let ticksPerQuarter = Double(max(1, Int(division & 0x7FFF)))

        struct TempoChange {
            let tick: UInt64
            let microsecondsPerQuarter: Double
        }

        struct RawTrackNote {
            let pitch: Int
            let startTick: UInt64
            let endTick: UInt64
            let velocity: Int
        }

        struct RawTrack {
            let index: Int
            var name: String
            var notes: [RawTrackNote]
        }

        var tempoMap: [TempoChange] = [TempoChange(tick: 0, microsecondsPerQuarter: 500_000.0)]
        var timeSigNum = 4
        var timeSigDen = 4
        var keySpec = KeySignatureSpec(root: .c, isMinor: false, fifths: 0)
        var detectedTitle: String?
        var rawTracks: [RawTrack] = []

        var offset = 8 + Int(headerLen)
        var parsedTrackIdx = 0

        while offset + 8 <= bytes.count && parsedTrackIdx < max(trackCount, 64) {
            guard bytes[offset] == 0x4D, bytes[offset + 1] == 0x54, bytes[offset + 2] == 0x72, bytes[offset + 3] == 0x6B else {
                // Skip unknown chunk safely.
                let skipLen = Int(readUInt32(bytes, offset: offset + 4))
                offset += 8 + max(0, skipLen)
                continue
            }

            let trackLen = Int(readUInt32(bytes, offset: offset + 4))
            let trackStart = offset + 8
            let trackEnd = min(bytes.count, trackStart + trackLen)
            offset = trackEnd

            var pos = trackStart
            var currentTick: UInt64 = 0
            var runningStatus: UInt8 = 0
            var trackName = "Track \(parsedTrackIdx + 1)"
            var activeNotes: [Int: (tick: UInt64, vel: Int)] = [:] // key: channel * 128 + pitch
            var finishedNotes: [RawTrackNote] = []

            while pos < trackEnd {
                let (delta, nextPos) = readVLQ(bytes, from: pos, limit: trackEnd)
                pos = nextPos
                currentTick += UInt64(delta)
                guard pos < trackEnd else { break }

                var status = bytes[pos]
                if status < 0x80 {
                    // Running status reuses last channel voice status byte.
                    status = runningStatus
                } else {
                    pos += 1
                    if status < 0xF0 {
                        runningStatus = status
                    }
                }

                if status == 0xFF {
                    // Meta event.
                    guard pos < trackEnd else { break }
                    let metaType = bytes[pos]
                    pos += 1
                    let (metaLen, dataPos) = readVLQ(bytes, from: pos, limit: trackEnd)
                    pos = dataPos
                    let metaEnd = min(trackEnd, pos + Int(metaLen))

                    switch metaType {
                    case 0x03: // Track / Sequence Name
                        if let str = String(bytes: bytes[pos..<metaEnd], encoding: .utf8)?
                            .trimmingCharacters(in: .whitespacesAndNewlines),
                           !str.isEmpty {
                            trackName = str
                            if detectedTitle == nil && parsedTrackIdx == 0 {
                                detectedTitle = str
                            }
                        }
                    case 0x51: // Set Tempo (3 bytes)
                        if metaEnd - pos >= 3 {
                            let us = Double(
                                (UInt32(bytes[pos]) << 16)
                                | (UInt32(bytes[pos + 1]) << 8)
                                | UInt32(bytes[pos + 2])
                            )
                            if us > 10_000 {
                                tempoMap.append(TempoChange(tick: currentTick, microsecondsPerQuarter: us))
                            }
                        }
                    case 0x58: // Time Signature
                        if metaEnd - pos >= 2 {
                            timeSigNum = max(1, min(12, Int(bytes[pos])))
                            let denPow = Int(bytes[pos + 1])
                            timeSigDen = max(2, min(16, 1 << min(4, denPow)))
                        }
                    case 0x59: // Key Signature
                        if metaEnd - pos >= 2 {
                            let sf = Int(Int8(bitPattern: bytes[pos]))
                            let mi = bytes[pos + 1] != 0
                            keySpec = KeySignatureSpec.from(fifths: sf, isMinor: mi)
                        }
                    default:
                        break
                    }
                    pos = metaEnd
                } else if status == 0xF0 || status == 0xF7 {
                    // SysEx event.
                    let (syxLen, dataPos) = readVLQ(bytes, from: pos, limit: trackEnd)
                    pos = min(trackEnd, dataPos + Int(syxLen))
                } else {
                    let eventType = status & 0xF0
                    let channel = Int(status & 0x0F)
                    let dataBytesCount: Int = switch eventType {
                    case 0xC0, 0xD0: 1
                    case 0x80, 0x90, 0xA0, 0xB0, 0xE0: 2
                    default: 0
                    }
                    guard pos + dataBytesCount <= trackEnd else { break }

                    // Skip percussion channel 10 (index 9).
                    if channel != 9 {
                        if eventType == 0x90 {
                            let pitch = Int(bytes[pos] & 0x7F)
                            let vel = Int(bytes[pos + 1] & 0x7F)
                            let key = channel * 128 + pitch
                            if vel > 0 {
                                if let open = activeNotes[key] {
                                    finishedNotes.append(RawTrackNote(pitch: pitch, startTick: open.tick, endTick: max(open.tick + 1, currentTick), velocity: open.vel))
                                }
                                activeNotes[key] = (currentTick, vel)
                            } else if let open = activeNotes.removeValue(forKey: key) {
                                finishedNotes.append(RawTrackNote(pitch: pitch, startTick: open.tick, endTick: max(open.tick + 1, currentTick), velocity: open.vel))
                            }
                        } else if eventType == 0x80 {
                            let pitch = Int(bytes[pos] & 0x7F)
                            let key = channel * 128 + pitch
                            if let open = activeNotes.removeValue(forKey: key) {
                                finishedNotes.append(RawTrackNote(pitch: pitch, startTick: open.tick, endTick: max(open.tick + 1, currentTick), velocity: open.vel))
                            }
                        }
                    }
                    pos += dataBytesCount
                }
            }

            // Flush any dangling held notes at track end.
            for (key, open) in activeNotes {
                let pitch = key % 128
                finishedNotes.append(RawTrackNote(pitch: pitch, startTick: open.tick, endTick: max(open.tick + UInt64(ticksPerQuarter / 2), currentTick), velocity: open.vel))
            }

            if !finishedNotes.isEmpty {
                rawTracks.append(RawTrack(index: parsedTrackIdx, name: trackName, notes: finishedNotes))
            }
            parsedTrackIdx += 1
        }

        guard !rawTracks.isEmpty else { throw MidiParserError.noPlayableNotes }

        // Sort tempo map and convert ticks -> seconds accurately.
        tempoMap.sort { $0.tick < $1.tick }
        let primaryBPM = max(40.0, min(240.0, 60_000_000.0 / (tempoMap.first?.microsecondsPerQuarter ?? 500_000.0)))

        func tickToSeconds(_ targetTick: UInt64) -> Double {
            var seconds = 0.0
            var lastTick: UInt64 = 0
            var currentUSPerQuarter = 500_000.0

            for change in tempoMap {
                if change.tick >= targetTick { break }
                if change.tick > lastTick {
                    let deltaTicks = Double(change.tick - lastTick)
                    seconds += (deltaTicks / ticksPerQuarter) * (currentUSPerQuarter / 1_000_000.0)
                    lastTick = change.tick
                }
                currentUSPerQuarter = change.microsecondsPerQuarter
            }
            if targetTick > lastTick {
                let deltaTicks = Double(targetTick - lastTick)
                seconds += (deltaTicks / ticksPerQuarter) * (currentUSPerQuarter / 1_000_000.0)
            }
            return seconds
        }

        // Determine smart hand hints for 2-track piano files.
        let medians = rawTracks.map { tr -> Int in
            let sorted = tr.notes.map(\.pitch).sorted()
            return sorted[sorted.count / 2]
        }

        var maxEndTime = 0.0
        var parsedTracks: [ParsedMidiTrack] = []

        for (i, raw) in rawTracks.enumerated() {
            let suggested: PianoHand
            let lowerName = raw.name.lowercased()
            if lowerName.contains("left") || lowerName.contains("bass") || lowerName.contains("lh") {
                suggested = .left
            } else if lowerName.contains("right") || lowerName.contains("treble") || lowerName.contains("rh") || lowerName.contains("melody") {
                suggested = .right
            } else if rawTracks.count == 2 {
                suggested = medians[i] >= medians[1 - i] ? .right : .left
            } else {
                suggested = .auto
            }

            let converted: [ExtractedMidiNote] = raw.notes.map { n in
                let start = tickToSeconds(n.startTick)
                let end = max(start + 0.08, tickToSeconds(n.endTick))
                maxEndTime = max(maxEndTime, end)
                return ExtractedMidiNote(
                    midiPitch: max(21, min(108, n.pitch)),
                    startTime: start,
                    duration: end - start,
                    velocity: max(24, min(127, n.velocity)),
                    handRaw: suggested.rawValue
                )
            }
            .sorted { $0.startTime < $1.startTime }

            let pitches = converted.map(\.midiPitch)
            parsedTracks.append(
                ParsedMidiTrack(
                    id: raw.index,
                    trackIndex: raw.index,
                    name: raw.name,
                    notes: converted,
                    minPitch: pitches.min() ?? 48,
                    maxPitch: pitches.max() ?? 72,
                    suggestedHand: suggested
                )
            )
        }

        return ParsedMidiFile(
            title: detectedTitle ?? fallbackTitle,
            bpm: primaryBPM,
            timeSignatureNumerator: timeSigNum,
            timeSignatureDenominator: timeSigDen,
            keyRoot: keySpec.root,
            keyIsMinor: keySpec.isMinor,
            duration: max(4.0, maxEndTime + 0.5),
            tracks: parsedTracks
        )
    }

    // MARK: - Binary Readers

    private static func readUInt32(_ bytes: [UInt8], offset: Int) -> UInt32 {
        (UInt32(bytes[offset]) << 24)
            | (UInt32(bytes[offset + 1]) << 16)
            | (UInt32(bytes[offset + 2]) << 8)
            | UInt32(bytes[offset + 3])
    }

    private static func readUInt16(_ bytes: [UInt8], offset: Int) -> UInt16 {
        (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
    }

    private static func readVLQ(_ bytes: [UInt8], from start: Int, limit: Int) -> (UInt32, Int) {
        var value: UInt32 = 0
        var pos = start
        var count = 0
        while pos < limit && count < 4 {
            let b = bytes[pos]
            pos += 1
            count += 1
            value = (value << 7) | UInt32(b & 0x7F)
            if (b & 0x80) == 0 { break }
        }
        return (value, pos)
    }
}

// MARK: - Derive Chords, Beats & Waveform from Symbolic MIDI / MusicXML Notes

nonisolated enum SymbolicScoreAnalyzer {
    /// Generates bar-aligned chord symbols, beat markers, and a visual note-density waveform from symbolic MIDI notes.
    static func analyze(
        notes: [ExtractedMidiNote],
        bpm: Double,
        timeSignatureNumerator: Int,
        timeSignatureDenominator: Int,
        duration: Double,
        extendedChords: Bool = true
    ) -> (chords: [AnalyzedChordSegment], beats: [DetectedBeat], waveform: [Float]) {
        let safeBPM = max(40.0, min(240.0, bpm))
        let num = max(1, min(12, timeSignatureNumerator))
        let den = [2, 4, 8].contains(timeSignatureDenominator) ? timeSignatureDenominator : 4
        let quarterDur = 60.0 / safeBPM
        let beatDur = quarterDur * (4.0 / Double(den))
        let barDur = beatDur * Double(num)
        let totalDur = max(duration, notes.map { $0.startTime + $0.duration }.max() ?? barDur)

        // 1. Build exact beat grid.
        var beats: [DetectedBeat] = []
        var t = 0.0
        var idx = 0
        while t < totalDur + 0.01 && idx < 4000 {
            let bar = (idx / num) + 1
            let beatInBar = (idx % num) + 1
            beats.append(DetectedBeat(timestamp: t, barIndex: bar, beatInBar: beatInBar, isDownbeat: beatInBar == 1))
            t += beatDur
            idx += 1
        }

        // 2. Detect harmonic chord symbols per bar (or half-bar if 4/4) using BigNote's ChromaAnalyzer.
        var chords: [AnalyzedChordSegment] = []
        let barCount = max(1, Int(ceil(totalDur / max(0.25, barDur))))
        for bar in 0..<barCount {
            let bStart = Double(bar) * barDur
            let bEnd = bStart + barDur
            let active = notes.filter { $0.startTime < bEnd - 0.04 && ($0.startTime + $0.duration) > bStart + 0.04 }
            guard !active.isEmpty else { continue }

            var chroma = Array(repeating: Float(0), count: 12)
            var lowestNote: ExtractedMidiNote?

            for n in active {
                let overlapStart = max(bStart, n.startTime)
                let overlapEnd = min(bEnd, n.startTime + n.duration)
                let weight = Float(max(0.1, overlapEnd - overlapStart)) * (Float(n.velocity) / 100.0)
                let pc = ((n.midiPitch % 12) + 12) % 12
                chroma[pc] += weight
                if lowestNote == nil || n.midiPitch < lowestNote!.midiPitch {
                    lowestNote = n
                }
            }

            let maxVal = chroma.max() ?? 1.0
            let peakNorm = maxVal > 1e-5 ? chroma.map { $0 / maxVal } : chroma
            let l2 = sqrt(chroma.reduce(0) { $0 + $1 * $1 })
            let normChroma = l2 > 1e-5 ? chroma.map { $0 / l2 } : chroma

            let bassPC = lowestNote.map { PitchClass.from(midiNote: $0.midiPitch) }
            let frame = ChromaFrameResult(
                chroma: normChroma,
                peakNormalizedChroma: peakNorm,
                bassPitchClass: bassPC,
                bassMidiNote: lowestNote?.midiPitch,
                bassStrength: 0.72,
                activeMidiNotes: active.map(\.midiPitch),
                rmsEnergy: 0.3
            )

            let estimate = ChromaAnalyzer.matchChord(frame: frame, extendedVocabulary: extendedChords)
            if let sym = estimate.symbol {
                chords.append(
                    AnalyzedChordSegment(
                        startTime: bStart,
                        endTime: bEnd,
                        barIndex: bar + 1,
                        beatInBar: 1,
                        symbol: sym,
                        confidence: max(0.84, estimate.confidence)
                    )
                )
            }
        }

        // 3. Build a clean 140-bar visual waveform envelope from note density & velocity.
        let bars = 140
        var waveform = Array(repeating: Float(0.08), count: bars)
        let sliceDur = max(0.05, totalDur / Double(bars))
        var maxEnergy: Float = 0.001
        for i in 0..<bars {
            let s = Double(i) * sliceDur
            let e = s + sliceDur
            let energy = notes
                .filter { $0.startTime < e && ($0.startTime + $0.duration) > s }
                .reduce(Float(0)) { $0 + Float($1.velocity) / 127.0 }
            waveform[i] = energy
            maxEnergy = max(maxEnergy, energy)
        }
        waveform = waveform.map { max(0.10, min(1.0, $0 / maxEnergy)) }

        return (chords, beats, waveform)
    }
}
