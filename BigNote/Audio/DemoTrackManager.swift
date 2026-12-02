//
//  DemoTrackManager.swift
//  BigNote
//

import Foundation
import SwiftData

/// Centralizes studio demo visibility, seeding, reset, and recording deletion.
@MainActor
enum DemoTrackManager {
    /// Sticky preference controlling whether canned studio demos appear in Library (default: off).
    static let showDemosKey = "bignote.showStudioDemos"
    /// Tracks whether the default studio demo set has been synthesized at least once.
    static let seededDemosKey = "bignote.seededDemos"

    static var totalDemoCount: Int { DemoTrackSynthesizer.seeds.count }

    private static var isWorking = false

    /// Seeds the 3 default studio demos when none are currently present in SwiftData.
    static func seedDemosIfEmpty(in modelContext: ModelContext, existingSongs: [Song]) async {
        guard !isWorking else { return }
        let hasAnyDemo = existingSongs.contains { $0.sourceType == .studioDemo }
        guard !hasAnyDemo else {
            UserDefaults.standard.set(true, forKey: seededDemosKey)
            return
        }

        isWorking = true
        defer { isWorking = false }

        await synthesizeAndInsertAllSeeds(in: modelContext)
        UserDefaults.standard.set(true, forKey: seededDemosKey)
    }

    /// Removes any existing studio demos (including their WAV files) and restores the full fresh default set.
    static func resetDemos(in modelContext: ModelContext, existingSongs: [Song]) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }

        let existingDemos = existingSongs.filter { $0.sourceType == .studioDemo }
        for demo in existingDemos {
            if let url = demo.audioFileURL {
                try? FileManager.default.removeItem(at: url)
            }
            modelContext.delete(demo)
        }
        try? modelContext.save()

        await synthesizeAndInsertAllSeeds(in: modelContext)
        UserDefaults.standard.set(true, forKey: seededDemosKey)
        UserDefaults.standard.set(true, forKey: showDemosKey)
    }

    static func deleteSong(_ song: Song, in modelContext: ModelContext) {
        if let url = song.audioFileURL {
            PlaybackAudioCache.removeCachedPCM(for: url)
            try? FileManager.default.removeItem(at: url)
        }
        modelContext.delete(song)
        try? modelContext.save()
    }

    static func deleteSongs(_ songs: [Song], in modelContext: ModelContext) {
        guard !songs.isEmpty else { return }
        for song in songs {
            if let url = song.audioFileURL {
                PlaybackAudioCache.removeCachedPCM(for: url)
                try? FileManager.default.removeItem(at: url)
            }
            modelContext.delete(song)
        }
        try? modelContext.save()
    }

    private static func synthesizeAndInsertAllSeeds(in modelContext: ModelContext) async {
        for seed in DemoTrackSynthesizer.seeds {
            do {
                let synth = try await Task.detached(priority: .userInitiated) {
                    try DemoTrackSynthesizer.synthesizeWAV(for: seed)
                }.value

                let song = Song(
                    title: seed.title,
                    artist: seed.artist,
                    duration: synth.duration,
                    bpm: seed.bpm,
                    detectedKeyRoot: seed.keyRoot,
                    detectedKeyIsMinor: seed.keyIsMinor,
                    sourceType: .studioDemo,
                    audioFileName: synth.fileName,
                    waveformSamples: synth.waveform,
                    colorSeed: seed.colorSeed
                )

                let beatDur = 60.0 / seed.bpm
                let barDur = beatDur * 4.0

                for (idx, chord) in seed.progression.enumerated() {
                    let start = Double(idx) * barDur
                    song.chords.append(
                        ChordEvent(
                            startTime: start,
                            endTime: start + barDur,
                            barIndex: idx + 1,
                            beatInBar: 1,
                            symbol: chord,
                            confidence: 0.96
                        )
                    )
                    for b in 0..<4 {
                        song.beats.append(
                            BeatMarker(
                                timestamp: start + Double(b) * beatDur,
                                barIndex: idx + 1,
                                beatInBar: b + 1,
                                isDownbeat: b == 0
                            )
                        )
                    }
                    for midi in chord.auditionMidiNotes() {
                        song.midiNotes.append(
                            MidiNoteEvent(
                                midiPitch: midi,
                                startTime: start,
                                duration: barDur * 0.92,
                                velocity: 94
                            )
                        )
                    }
                }

                for lyric in seed.lyrics {
                    let start = Double(lyric.bar - 1) * barDur
                    song.lyrics.append(
                        LyricLine(
                            startTime: start,
                            endTime: start + barDur * 1.9,
                            text: lyric.text
                        )
                    )
                }

                modelContext.insert(song)
            } catch {
                // Skip failed demo seed gracefully.
            }
        }
        try? modelContext.save()
    }
}
