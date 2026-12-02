//
//  AudioFileAnalyzer.swift
//  BigNote
//

import AVFoundation
import Accelerate
import Foundation

nonisolated struct AnalyzedChordSegment: Sendable {
    let startTime: Double
    let endTime: Double
    let barIndex: Int
    let beatInBar: Int
    let symbol: ChordSymbol
    let confidence: Double
}

nonisolated struct SongAnalysisResult: Sendable {
    let duration: Double
    let bpm: Double
    let timeSignatureNumerator: Int
    let keyRoot: PitchClass
    let keyIsMinor: Bool
    let waveformSamples: [Float]
    let chords: [AnalyzedChordSegment]
    let beats: [DetectedBeat]
    let midiNotes: [ExtractedMidiNote]
}

nonisolated enum AudioAnalysisError: LocalizedError {
    case unreadableTrack
    case emptyAudio

    var errorDescription: String? {
        switch self {
        case .unreadableTrack: "Could not read an audio track from this file."
        case .emptyAudio: "The selected file contains no audio samples."
        }
    }
}

actor AudioFileAnalyzer {
    /// Decodes audio or video file into mono PCM and runs full chord, beat, key, waveform, and MIDI analysis.
    func analyze(
        url: URL,
        extendedChords: Bool = true,
        progress: (@Sendable (Double, String) -> Void)? = nil
    ) async throws -> SongAnalysisResult {
        progress?(0.08, "Decoding audio track…")
        let (samples, sampleRate) = try await decodeMonoPCM(from: url, targetSampleRate: 22_050)
        guard !samples.isEmpty else { throw AudioAnalysisError.emptyAudio }

        let duration = Double(samples.count) / sampleRate
        progress?(0.26, "Building waveform & spectrum…")
        let waveform = computeWaveform(samples: samples, targetBars: 140)

        // Compute chromagram windows across the entire track.
        progress?(0.42, "Detecting chords & voicings…")
        let frameSize = 4096
        let hopSize = Int(sampleRate * 0.25) // 4 frames/sec
        var globalChroma = Array(repeating: Float(0), count: 12)
        var rawFrames: [(time: Double, frame: ChromaFrameResult)] = []

        var offset = 0
        while offset + frameSize <= samples.count {
            try Task.checkCancellation()
            let slice = Array(samples[offset..<(offset + frameSize)])
            let frame = ChromaAnalyzer.analyzeFrame(samples: slice, sampleRate: sampleRate, fftSize: frameSize)
            rawFrames.append((Double(offset + frameSize / 2) / sampleRate, frame))
            for i in 0..<12 {
                globalChroma[i] += frame.chroma[i]
            }
            offset += hopSize
        }

        progress?(0.64, "Tracking beats, bars & key…")
        let beatKey = BeatAndKeyDetector.analyze(
            samples: samples,
            sampleRate: sampleRate,
            averageChroma: globalChroma
        )

        // Quantize chords cleanly to half-bar / bar intervals using the beat grid!
        progress?(0.78, "Aligning chords to bars…")
        let quantizedChords = buildBarAlignedChords(
            beats: beatKey.beats,
            duration: duration,
            samples: samples,
            sampleRate: sampleRate,
            extendedChords: extendedChords
        )

        progress?(0.90, "Extracting polyphonic MIDI notes…")
        let midiNotes = MidiExtractor.extractNotes(samples: samples, sampleRate: sampleRate)

        progress?(1.0, "Ready")
        return SongAnalysisResult(
            duration: duration,
            bpm: beatKey.bpm,
            timeSignatureNumerator: beatKey.timeSignatureNumerator,
            keyRoot: beatKey.keyRoot,
            keyIsMinor: beatKey.keyIsMinor,
            waveformSamples: waveform,
            chords: quantizedChords,
            beats: beatKey.beats,
            midiNotes: midiNotes
        )
    }

    // MARK: - Helpers

    private func decodeMonoPCM(from url: URL, targetSampleRate: Double) async throws -> ([Float], Double) {
        let asset = AVURLAsset(url: url)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let track = audioTracks.first else {
            throw AudioAnalysisError.unreadableTrack
        }

        let reader = try AVAssetReader(asset: asset)
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: targetSampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]

        let output = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw AudioAnalysisError.unreadableTrack }
        reader.add(output)
        reader.startReading()

        var samples: [Float] = []
        // Cap analysis buffer at 60 minutes (matching Chord ai Pro's 1-hour track support).
        let maxSamples = Int(targetSampleRate * 3600.0)

        while reader.status == .reading, samples.count < maxSamples {
            try Task.checkCancellation()
            guard let sampleBuffer = output.copyNextSampleBuffer() else { break }
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }

            let byteLength = CMBlockBufferGetDataLength(blockBuffer)
            let floatCount = byteLength / MemoryLayout<Float>.size
            guard floatCount > 0 else { continue }

            var chunk = Array(repeating: Float(0), count: floatCount)
            chunk.withUnsafeMutableBytes { dest in
                _ = CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: byteLength, destination: dest.baseAddress!)
            }
            samples.append(contentsOf: chunk)
        }

        return (samples, targetSampleRate)
    }

    private func computeWaveform(samples: [Float], targetBars: Int) -> [Float] {
        guard !samples.isEmpty, targetBars > 0 else { return [] }
        let bucketSize = max(1, samples.count / targetBars)
        var peaks: [Float] = []
        peaks.reserveCapacity(targetBars)

        var maxPeak: Float = 0.001
        for i in 0..<targetBars {
            let start = i * bucketSize
            let end = min(samples.count, start + bucketSize)
            if start >= end { break }
            var peak: Float = 0
            samples.withUnsafeBufferPointer { ptr in
                vDSP_maxmgv(ptr.baseAddress! + start, 1, &peak, vDSP_Length(end - start))
            }
            peaks.append(peak)
            maxPeak = max(maxPeak, peak)
        }

        return peaks.map { max(0.08, min(1.0, $0 / maxPeak)) }
    }

    private func buildBarAlignedChords(
        beats: [DetectedBeat],
        duration: Double,
        samples: [Float],
        sampleRate: Double,
        extendedChords: Bool
    ) -> [AnalyzedChordSegment] {
        // Group beats into 2-beat (half-bar) windows for responsive chord changes, then merge identical adjacent chords.
        var windows: [(start: Double, end: Double, bar: Int, beat: Int)] = []

        if beats.count >= 2 {
            var idx = 0
            while idx < beats.count {
                let start = beats[idx].timestamp
                let nextIdx = min(beats.count - 1, idx + 2)
                let end = (idx + 2 < beats.count) ? beats[nextIdx].timestamp : duration
                if end > start + 0.15 {
                    windows.append((start, end, beats[idx].barIndex, beats[idx].beatInBar))
                }
                idx += 2
            }
        } else {
            // Fallback 1.5s windows if track is arrhythmic / ambient.
            var t = 0.0
            var bar = 1
            while t < duration - 0.2 {
                windows.append((t, min(duration, t + 1.5), bar, 1))
                t += 1.5
                bar += 1
            }
        }

        var rawSegments: [AnalyzedChordSegment] = []
        for win in windows {
            let sIdx = max(0, Int(win.start * sampleRate))
            let eIdx = min(samples.count, Int(win.end * sampleRate))
            guard eIdx - sIdx >= 1024 else { continue }

            // Average chromagram over up to 3 sub-frames inside the window for stability.
            let subCount = min(3, max(1, (eIdx - sIdx) / 4096))
            var avgChroma = Array(repeating: Float(0), count: 12)
            var bassVotes: [PitchClass: Float] = [:]
            var maxRMS: Float = 0

            for k in 0..<subCount {
                let subStart = sIdx + (k * max(0, (eIdx - sIdx - 4096))) / max(1, subCount)
                let subEnd = min(eIdx, subStart + 4096)
                let slice = Array(samples[subStart..<subEnd])
                let frame = ChromaAnalyzer.analyzeFrame(samples: slice, sampleRate: sampleRate, fftSize: 4096)
                for b in 0..<12 { avgChroma[b] += frame.chroma[b] }
                if let bass = frame.bassPitchClass {
                    bassVotes[bass, default: 0] += frame.bassStrength
                }
                maxRMS = max(maxRMS, frame.rmsEnergy)
            }

            var peakMax: Float = 0
            vDSP_maxv(avgChroma, 1, &peakMax, 12)
            let peakNorm: [Float] = peakMax > 1e-5
                ? avgChroma.map { $0 / peakMax }
                : Array(repeating: 0, count: 12)

            var normSq: Float = 0
            vDSP_svesq(avgChroma, 1, &normSq, 12)
            let norm = sqrt(normSq)
            if norm > 1e-5 {
                var inv = 1.0 / norm
                vDSP_vsmul(avgChroma, 1, &inv, &avgChroma, 1, 12)
            }

            let dominantBass = bassVotes.max(by: { $0.value < $1.value })
            let mergedFrame = ChromaFrameResult(
                chroma: avgChroma,
                peakNormalizedChroma: peakNorm,
                bassPitchClass: dominantBass?.key,
                bassMidiNote: dominantBass.map { 36 + $0.key.rawValue },
                bassStrength: (dominantBass?.value ?? 0) / Float(subCount),
                activeMidiNotes: [],
                rmsEnergy: maxRMS
            )

            let estimate = ChromaAnalyzer.matchChord(frame: mergedFrame, extendedVocabulary: extendedChords)
            if let symbol = estimate.symbol {
                rawSegments.append(
                    AnalyzedChordSegment(
                        startTime: win.start,
                        endTime: win.end,
                        barIndex: win.bar,
                        beatInBar: win.beat,
                        symbol: symbol,
                        confidence: estimate.confidence
                    )
                )
            }
        }

        // Merge consecutive identical chords into clean bar-length tiles (max 1 bar per tile so visual pacing stays lively).
        var merged: [AnalyzedChordSegment] = []
        for seg in rawSegments {
            if let last = merged.last,
               last.symbol == seg.symbol,
               last.barIndex == seg.barIndex {
                merged[merged.count - 1] = AnalyzedChordSegment(
                    startTime: last.startTime,
                    endTime: seg.endTime,
                    barIndex: last.barIndex,
                    beatInBar: last.beatInBar,
                    symbol: last.symbol,
                    confidence: (last.confidence + seg.confidence) * 0.5
                )
            } else {
                merged.append(seg)
            }
        }

        return merged
    }
}
