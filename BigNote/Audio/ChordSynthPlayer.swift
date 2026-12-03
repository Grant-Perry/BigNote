//
//  ChordSynthPlayer.swift
//  BigNote
//

import AVFoundation
import Foundation

/// Lightweight polyphonic chord auditioner so tapping any chord diagram or tile plays it immediately.
@MainActor
final class ChordSynthPlayer {
    static let shared = ChordSynthPlayer()

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private var isConfigured = false

    private init() {}

    func play(midiNotes: [Int]) {
        guard !midiNotes.isEmpty else { return }
        configureIfNeeded()

        let sampleRate: Double = 44_100
        let duration: Double = 1.35
        let frameCount = Int(sampleRate * duration)

        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)) else {
            return
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)

        let left = buffer.floatChannelData![0]
        let right = buffer.floatChannelData![1]
        for i in 0..<frameCount {
            left[i] = 0
            right[i] = 0
        }

        let sortedNotes = midiNotes.sorted()
        let perVoiceAmp: Float = 0.34 / Float(max(1, sortedNotes.count))

        for (index, midi) in sortedNotes.enumerated() {
            let freq = 440.0 * pow(2.0, Double(midi - 69) / 12.0)
            let strumDelay = Int(Double(index) * 0.028 * sampleRate)
            let pan = Float(0.38 + 0.24 * (Double(index) / Double(max(1, sortedNotes.count - 1))))

            for n in strumDelay..<frameCount {
                let t = Double(n - strumDelay) / sampleRate
                let env = Float(min(1.0, t / 0.012) * exp(-t * 2.4))
                let s = Float(
                    sin(2.0 * .pi * freq * t)
                    + 0.30 * sin(4.0 * .pi * freq * t) * exp(-t * 3.5)
                    + 0.10 * sin(6.0 * .pi * freq * t) * exp(-t * 5.0)
                ) * env * perVoiceAmp

                left[n] += s * (1.0 - pan * 0.5)
                right[n] += s * (0.5 + pan * 0.5)
            }
        }

        do {
            // Preserve .playAndRecord while Live Mic is active so tapping a chord never kills recording.
            let session = AVAudioSession.sharedInstance()
            if session.category != .playAndRecord {
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            }
            try session.setActive(true)
            if !engine.isRunning {
                try engine.start()
            }
            playerNode.stop()
            playerNode.scheduleBuffer(buffer, at: nil, options: .interrupts)
            playerNode.play()
        } catch {
            // Silently ignore audition errors if simulator/hardware audio route is unavailable.
        }
    }

    private func configureIfNeeded() {
        guard !isConfigured else { return }
        engine.attach(playerNode)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        engine.connect(playerNode, to: engine.mainMixerNode, format: format)
        isConfigured = true
    }
}
