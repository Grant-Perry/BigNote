//
//  Song.swift
//  BigNote
//

import Foundation
import SwiftData

@Model
final class Song {
    #Index<Song>([\.title], [\.createdAt])

    var id: UUID
    var title: String
    var artist: String
    var createdAt: Date
    var lastPlayedAt: Date?
    var duration: Double
    var bpm: Double
    var timeSignatureNumerator: Int
    var timeSignatureDenominator: Int
    var detectedKeyRootRaw: Int
    var detectedKeyIsMinor: Bool
    var sourceTypeRaw: String
    var sourceURLString: String?
    /// Relative filename inside Application Support/BigNoteAudio/.
    var audioFileName: String?
    var waveformSamples: [Float]
    var isFavorite: Bool
    var colorSeed: Int
    var preferredCapo: Int
    var transposeSemitones: Int

    @Relationship(deleteRule: .cascade, inverse: \ChordEvent.song)
    var chords: [ChordEvent] = []

    @Relationship(deleteRule: .cascade, inverse: \BeatMarker.song)
    var beats: [BeatMarker] = []

    @Relationship(deleteRule: .cascade, inverse: \LyricLine.song)
    var lyrics: [LyricLine] = []

    @Relationship(deleteRule: .cascade, inverse: \MidiNoteEvent.song)
    var midiNotes: [MidiNoteEvent] = []

    @Relationship(deleteRule: .nullify)
    var playlists: [Playlist] = []

    init(
        id: UUID = UUID(),
        title: String,
        artist: String = "Unknown Artist",
        createdAt: Date = Date(),
        duration: Double = 0,
        bpm: Double = 120,
        timeSignatureNumerator: Int = 4,
        timeSignatureDenominator: Int = 4,
        detectedKeyRoot: PitchClass = .c,
        detectedKeyIsMinor: Bool = false,
        sourceType: SongSourceType = .localFile,
        sourceURLString: String? = nil,
        audioFileName: String? = nil,
        waveformSamples: [Float] = [],
        isFavorite: Bool = false,
        colorSeed: Int = 0,
        preferredCapo: Int = 0,
        transposeSemitones: Int = 0
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.createdAt = createdAt
        self.duration = duration
        self.bpm = bpm
        self.timeSignatureNumerator = timeSignatureNumerator
        self.timeSignatureDenominator = timeSignatureDenominator
        self.detectedKeyRootRaw = detectedKeyRoot.rawValue
        self.detectedKeyIsMinor = detectedKeyIsMinor
        self.sourceTypeRaw = sourceType.rawValue
        self.sourceURLString = sourceURLString
        self.audioFileName = audioFileName
        self.waveformSamples = waveformSamples
        self.isFavorite = isFavorite
        self.colorSeed = colorSeed
        self.preferredCapo = preferredCapo
        self.transposeSemitones = transposeSemitones
    }

    var sourceType: SongSourceType {
        get { SongSourceType(rawValue: sourceTypeRaw) ?? .localFile }
        set { sourceTypeRaw = newValue.rawValue }
    }

    var detectedKeyRoot: PitchClass {
        get { PitchClass(rawValue: detectedKeyRootRaw) ?? .c }
        set { detectedKeyRootRaw = newValue.rawValue }
    }

    var keyDisplayString: String {
        let effectiveRoot = detectedKeyRoot.transposed(by: transposeSemitones)
        return effectiveRoot.displayName() + (detectedKeyIsMinor ? "m" : " Major")
    }

    var sortedChords: [ChordEvent] {
        chords.sorted { $0.startTime < $1.startTime }
    }

    var sortedBeats: [BeatMarker] {
        beats.sorted { $0.timestamp < $1.timestamp }
    }

    var sortedLyrics: [LyricLine] {
        lyrics.sorted { $0.startTime < $1.startTime }
    }

    var sortedMidiNotes: [MidiNoteEvent] {
        midiNotes.sorted { $0.startTime < $1.startTime }
    }

    var audioFileURL: URL? {
        guard let audioFileName else { return nil }
        return SongAudioStorage.fileURL(for: audioFileName)
    }

    func activeChord(at time: Double) -> ChordEvent? {
        let ordered = sortedChords
        return ordered.last(where: { $0.startTime <= time + 0.04 }) ?? ordered.first
    }
}

nonisolated enum SongAudioStorage {
    static var directoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("BigNoteAudio", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func fileURL(for fileName: String) -> URL {
        directoryURL.appendingPathComponent(fileName)
    }
}
