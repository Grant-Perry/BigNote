//
//  PlaybackAudioCache.swift
//  BigNote
//

import AVFoundation
import Foundation

/// Decodes compressed media (MP3, M4A, AAC, MP4, MOV) via AVAssetReader into a cached uncompressed PCM `.caf`
/// so AVAudioPlayerNode playback and seeking match AudioFileAnalyzer's AVAssetReader timeline sample-for-sample.
nonisolated enum PlaybackAudioCache {
    private static let pcmExtensions: Set<String> = ["wav", "caf", "aif", "aiff"]

    static func isUncompressedPCM(_ url: URL) -> Bool {
        pcmExtensions.contains(url.pathExtension.lowercased())
    }

    static var cacheDirectoryURL: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("BigNotePlaybackCache", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func cachedPCMURL(for sourceURL: URL) -> URL {
        let attrs = try? FileManager.default.attributesOfItem(atPath: sourceURL.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let modTime = Int(((attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0).rounded())
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let sanitized = baseName.replacingOccurrences(of: "/", with: "_")
        return cacheDirectoryURL.appendingPathComponent("\(sanitized)-\(size)-\(modTime)-v2.caf")
    }

    static func existingCachedPCMURL(for sourceURL: URL) -> URL? {
        if isUncompressedPCM(sourceURL) {
            return sourceURL
        }
        let target = cachedPCMURL(for: sourceURL)
        return FileManager.default.fileExists(atPath: target.path) ? target : nil
    }

    static func removeCachedPCM(for sourceURL: URL) {
        guard !isUncompressedPCM(sourceURL) else { return }
        let target = cachedPCMURL(for: sourceURL)
        try? FileManager.default.removeItem(at: target)
    }

    /// Returns a sample-accurate uncompressed PCM file URL aligned identically to AudioFileAnalyzer's AVAssetReader output.
    static func ensurePCMFile(for sourceURL: URL) async throws -> URL {
        if isUncompressedPCM(sourceURL) {
            return sourceURL
        }

        let destination = cachedPCMURL(for: sourceURL)
        if FileManager.default.fileExists(atPath: destination.path) {
            return destination
        }

        let asset = AVURLAsset(url: sourceURL)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let track = audioTracks.first else {
            return sourceURL
        }

        // Preserve native sample rate when valid (floor at 44.1 kHz so HE-AAC / SBR files keep full bandwidth).
        let nativeSampleRate: Double = await {
            guard let descriptions = try? await track.load(.formatDescriptions),
                  let first = descriptions.first,
                  let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(first)?.pointee,
                  asbd.mSampleRate >= 8_000, asbd.mSampleRate <= 192_000 else {
                return 44_100.0
            }
            if asbd.mSampleRate < 32_000 {
                // HE-AAC often advertises half-rate base ASBD (22.05 / 24 kHz); double it cleanly.
                return min(96_000.0, asbd.mSampleRate * 2.0)
            }
            return asbd.mSampleRate
        }()

        let channelCount = 2
        let reader = try AVAssetReader(asset: asset)
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: nativeSampleRate,
            AVNumberOfChannelsKey: channelCount,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]

        let output = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return sourceURL }
        reader.add(output)
        guard reader.startReading() else { return sourceURL }

        let tempURL = cacheDirectoryURL.appendingPathComponent("\(UUID().uuidString).caf")
        defer {
            if FileManager.default.fileExists(atPath: tempURL.path) {
                try? FileManager.default.removeItem(at: tempURL)
            }
        }

        guard let interleavedFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: nativeSampleRate,
            channels: AVAudioChannelCount(channelCount),
            interleaved: true
        ) else {
            return sourceURL
        }

        do {
            let outFile = try AVAudioFile(
                forWriting: tempURL,
                settings: outputSettings,
                commonFormat: .pcmFormatFloat32,
                interleaved: true
            )

            let bytesPerFrame = channelCount * MemoryLayout<Float>.size
            while reader.status == .reading {
                try Task.checkCancellation()
                var finishedReading = false
                try autoreleasepool {
                    guard let sampleBuffer = output.copyNextSampleBuffer() else {
                        finishedReading = true
                        return
                    }
                    guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }

                    let byteLength = CMBlockBufferGetDataLength(blockBuffer)
                    let frameCount = byteLength / bytesPerFrame
                    let copyBytes = frameCount * bytesPerFrame
                    guard frameCount > 0,
                          copyBytes > 0,
                          let pcmBuffer = AVAudioPCMBuffer(
                              pcmFormat: interleavedFormat,
                              frameCapacity: AVAudioFrameCount(frameCount)
                          ) else {
                        return
                    }
                    pcmBuffer.frameLength = AVAudioFrameCount(frameCount)
                    let audioBuffer = pcmBuffer.mutableAudioBufferList.pointee.mBuffers
                    guard let mData = audioBuffer.mData,
                          Int(audioBuffer.mDataByteSize) >= copyBytes else {
                        return
                    }
                    let status = CMBlockBufferCopyDataBytes(
                        blockBuffer,
                        atOffset: 0,
                        dataLength: copyBytes,
                        destination: mData
                    )
                    if status == kCMBlockBufferNoErr {
                        try outFile.write(from: pcmBuffer)
                    }
                }
                if finishedReading { break }
            }
        }

        guard reader.status == .completed else {
            return sourceURL
        }

        if FileManager.default.fileExists(atPath: destination.path) {
            try? FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: tempURL, to: destination)
        return destination
    }
}
