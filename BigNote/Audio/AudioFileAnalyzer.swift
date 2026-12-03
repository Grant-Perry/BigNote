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
        let (rawSamples, sampleRate) = try await decodeMonoPCM(from: url, targetSampleRate: 22_050)
        guard !rawSamples.isEmpty else { throw AudioAnalysisError.emptyAudio }

        // Normalize quiet live microphone recordings (up to +24 dB) so beat, chord, and MIDI
        // detectors analyze soft room captures with the same fidelity as studio files.
        let samples = normalizeQuietRecording(rawSamples)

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

    private func normalizeQuietRecording(_ input: [Float]) -> [Float] {
        guard !input.isEmpty else { return input }
        var peak: Float = 0
        vDSP_maxmgv(input, 1, &peak, vDSP_Length(input.count))
        guard peak > 0.0004, peak < 0.45 else { return input }
        var gain = min(16.0, 0.85 / peak)
        var out = Array(repeating: Float(0), count: input.count)
        vDSP_vsmul(input, 1, &gain, &out, 1, vDSP_Length(input.count))
        return out
    }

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
        // Analyze every individual DP-tracked beat so chord changes lock tightly to the real onset,
        // then smooth isolated 1-beat melody glitches and merge identical adjacent beats within a bar.
        var windows: [(start: Double, end: Double, bar: Int, beat: Int)] = []

        if beats.count >= 2 {
            for idx in 0..<beats.count {
                let start = beats[idx].timestamp
                let end = (idx + 1 < beats.count) ? beats[idx + 1].timestamp : duration
                if end > start + 0.12 {
                    windows.append((start, end, beats[idx].barIndex, beats[idx].beatInBar))
                }
            }
        } else {
            // Fallback 0.75s windows if track is arrhythmic / ambient.
            var t = 0.0
            var bar = 1
            var beat = 1
            while t < duration - 0.15 {
                windows.append((t, min(duration, t + 0.75), bar, beat))
                t += 0.75
                beat += 1
                if beat > 4 {
                    beat = 1
                    bar += 1
                }
            }
        }

        let silenceHop = max(256, Int(sampleRate * 0.025)) // 25ms silence trim resolution
        var rawSegments: [AnalyzedChordSegment] = []

        for win in windows {
            var sIdx = max(0, Int(win.start * sampleRate))
            let eIdx = min(samples.count, Int(win.end * sampleRate))
            guard eIdx - sIdx >= 1024 else { continue }

            // Trim leading silence inside this beat (prevents Chord #1 or post-break chords
            // from starting 1-2 beats early during dead silence).
            var trimmedStart = win.start
            if rawSegments.isEmpty || (win.start - (rawSegments.last?.endTime ?? 0)) > 0.25 {
                while sIdx + silenceHop < eIdx - 1024 {
                    var ms: Float = 0
                    samples.withUnsafeBufferPointer { ptr in
                        vDSP_measqv(ptr.baseAddress! + sIdx, 1, &ms, vDSP_Length(silenceHop))
                    }
                    if sqrt(ms) >= 0.005 { break }
                    sIdx += silenceHop
                }
                trimmedStart = Double(sIdx) / sampleRate
            }
            guard eIdx - sIdx >= 1024, win.end > trimmedStart + 0.10 else { continue }

            // Sample up to 3 evenly spaced sub-frames across the full audible beat.
            let winLen = eIdx - sIdx
            let subSize = min(4096, winLen)
            let subCount = min(3, max(1, winLen / max(1, subSize / 2)))
            let maxOffset = max(0, winLen - subSize)
            var avgChroma = Array(repeating: Float(0), count: 12)
            var bassVotes: [PitchClass: Float] = [:]
            var maxRMS: Float = 0

            for k in 0..<subCount {
                let subOffset = subCount > 1 ? (k * maxOffset) / (subCount - 1) : 0
                let subStart = sIdx + subOffset
                let subEnd = min(eIdx, subStart + subSize)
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
                        startTime: trimmedStart,
                        endTime: win.end,
                        barIndex: win.bar,
                        beatInBar: win.beat,
                        symbol: symbol,
                        confidence: estimate.confidence
                    )
                )
            }
        }

        // Smooth isolated 1-beat glitches (A -> weak B -> A) caused by passing melody notes.
        if rawSegments.count >= 3 {
            for i in 1..<(rawSegments.count - 1) {
                let prev = rawSegments[i - 1]
                let cur = rawSegments[i]
                let next = rawSegments[i + 1]
                if prev.symbol == next.symbol,
                   cur.symbol != prev.symbol,
                   (cur.endTime - cur.startTime) < 0.9,
                   cur.confidence < max(prev.confidence, next.confidence) + 0.12 {
                    rawSegments[i] = AnalyzedChordSegment(
                        startTime: cur.startTime,
                        endTime: cur.endTime,
                        barIndex: cur.barIndex,
                        beatInBar: cur.beatInBar,
                        symbol: prev.symbol,
                        confidence: (prev.confidence + next.confidence) * 0.5
                    )
                }
            }
        }

        // Merge consecutive identical chords within the same bar so visual pacing stays crisp
        // while preserving exact mid-bar chord changes (beat 2, 3, or 4).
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
