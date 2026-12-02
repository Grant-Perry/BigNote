//
//  AudioPlaybackEngine.swift
//  BigNote
//

import AVFoundation
import Foundation
import Observation
import QuartzCore

@MainActor
@Observable
final class AudioPlaybackEngine {
    /// Optional user fine-tune trim in milliseconds (0 = automatic hardware/Bluetooth latency compensation).
    static let syncOffsetMsKey = "bignote.visualSyncOffsetMs"

    var isPlaying = false
    var currentTime: Double = 0
    var duration: Double = 0
    var hasAudioTrack = false
    var hasVideoTrack = false
    var loadedMediaURL: URL?

    var playbackRate: Float = 1.0 {
        didSet {
            timePitch.rate = playbackRate
            syncTimePitchRoutingIfNeeded()
        }
    }
    var pitchShiftSemitones: Int = 0 {
        didSet {
            timePitch.pitch = Float(pitchShiftSemitones * 100)
            syncTimePitchRoutingIfNeeded()
        }
    }
    var stemMixer = StemMixerState() {
        didSet { applyStemEQ() }
    }

    // Piano Ink Multi-Source Mix & Hand Practice Controls
    var originalAudioVolume: Float = 1.0 {
        didSet { applyStemEQ() }
    }
    var pianoScoreVolume: Float = 0.0 {
        didSet { MidiScoreSynthEngine.shared.volume = pianoScoreVolume }
    }
    var pianoVoice: PianoVoicePreset = .concertGrand {
        didSet { MidiScoreSynthEngine.shared.preset = pianoVoice }
    }
    var playRightHand: Bool = true
    var playLeftHand: Bool = true

    var loopStart: Double?
    var loopEnd: Double?
    var isLoopEnabled = false
    var isMetronomeEnabled = false

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let clickNode = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let stemEQ = AVAudioUnitEQ(numberOfBands: 4)

    private var audioFile: AVAudioFile?
    private var fileSampleRate: Double = 44_100
    private var isGraphBuilt = false
    private var isTimePitchConnected = false
    private var tickerTask: Task<Void, Never>?
    private var prepareAudioTask: Task<Void, Never>?
    private var pendingPlayTask: Task<Void, Never>?
    private var beatTimestamps: [Double] = []
    private var lastTriggeredBeatIndex: Int = -1
    private var clickBuffer: AVAudioPCMBuffer?

    // Continuous hardware-sample-locked audible clock state (zero drift, zero upstream pull-ahead)
    private var scheduledStartFrame: AVAudioFramePosition = 0
    private var lastTrueAudioTime: Double = 0

    // Symbolic MIDI Score playback tracking
    private var scoreNotes: [ScorePlayableNote] = []
    private var nextScoreNoteIndex: Int = 0
    private var lastWallClock: Double = 0

    func load(
        url: URL?,
        fallbackDuration: Double = 0,
        beats: [Double] = [],
        scoreNotes: [ScorePlayableNote] = []
    ) {
        stop()
        prepareAudioTask?.cancel()
        prepareAudioTask = nil
        pendingPlayTask?.cancel()
        pendingPlayTask = nil

        beatTimestamps = beats.sorted()
        lastTriggeredBeatIndex = -1
        self.scoreNotes = scoreNotes.sorted { $0.startTime < $1.startTime }
        nextScoreNoteIndex = 0
        loadedMediaURL = url
        hasVideoTrack = false

        if let url {
            if let readyPCMURL = PlaybackAudioCache.existingCachedPCMURL(for: url) {
                configureAudioFile(at: readyPCMURL, fallbackDuration: fallbackDuration, originalURL: url)
            } else {
                // First time opening a compressed file (MP3/M4A/MP4): decode via AVAssetReader into a cached PCM `.caf`
                // so playback sample 0 & every seek match AudioFileAnalyzer's AVAssetReader timeline sample-for-sample.
                audioFile = nil
                hasAudioTrack = true
                duration = max(fallbackDuration, scoreNotes.map(\.endTime).max() ?? 0)
                originalAudioVolume = 1.0
                pianoScoreVolume = 0.0

                let sourceURL = url
                let fallbackDur = fallbackDuration
                prepareAudioTask = Task { [weak self] in
                    let resolvedURL = await Task.detached(priority: .userInitiated) {
                        (try? await PlaybackAudioCache.ensurePCMFile(for: sourceURL)) ?? sourceURL
                    }.value
                    guard !Task.isCancelled else { return }
                    guard let self, self.loadedMediaURL == sourceURL else { return }
                    self.configureAudioFile(at: resolvedURL, fallbackDuration: fallbackDur, originalURL: sourceURL)
                }
            }

            // Check asynchronously if this local file also carries a video track (MP4/MOV).
            let assetURL = url
            Task { [weak self] in
                let asset = AVURLAsset(url: assetURL)
                let videoTracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
                await MainActor.run {
                    if self?.loadedMediaURL == assetURL {
                        self?.hasVideoTrack = !videoTracks.isEmpty
                    }
                }
            }
        } else {
            audioFile = nil
            hasAudioTrack = false
            duration = max(fallbackDuration, scoreNotes.map(\.endTime).max() ?? 0)
            originalAudioVolume = 0.0
            pianoScoreVolume = 0.85
            ensureClickOnlyGraph()
        }

        currentTime = 0
        lastTrueAudioTime = 0
        scheduledStartFrame = 0
        loopStart = nil
        loopEnd = nil
        isLoopEnabled = false
        MidiScoreSynthEngine.shared.volume = pianoScoreVolume
        MidiScoreSynthEngine.shared.preset = pianoVoice
    }

    private func configureAudioFile(at playbackURL: URL, fallbackDuration: Double, originalURL: URL) {
        do {
            let file = try AVAudioFile(forReading: playbackURL)
            audioFile = file
            hasAudioTrack = true
            fileSampleRate = file.processingFormat.sampleRate
            let fileDuration = Double(file.length) / max(1, fileSampleRate)
            duration = max(fallbackDuration, fileDuration)
            originalAudioVolume = 1.0
            pianoScoreVolume = 0.0
            buildGraph(format: file.processingFormat)
            applyStemEQ()
        } catch {
            // Fallback: try original URL directly if cached PCM couldn't be opened.
            if playbackURL != originalURL, let fallbackFile = try? AVAudioFile(forReading: originalURL) {
                audioFile = fallbackFile
                hasAudioTrack = true
                fileSampleRate = fallbackFile.processingFormat.sampleRate
                duration = max(fallbackDuration, Double(fallbackFile.length) / max(1, fileSampleRate))
                originalAudioVolume = 1.0
                pianoScoreVolume = 0.0
                buildGraph(format: fallbackFile.processingFormat)
                applyStemEQ()
                return
            }
            audioFile = nil
            hasAudioTrack = false
            duration = max(fallbackDuration, scoreNotes.map(\.endTime).max() ?? 0)
            originalAudioVolume = 0.0
            pianoScoreVolume = 0.85
            ensureClickOnlyGraph()
        }
    }

    func updateScoreNotes(_ notes: [ScorePlayableNote], beats: [Double]? = nil, duration newDuration: Double? = nil) {
        scoreNotes = notes.sorted { $0.startTime < $1.startTime }
        if let beats {
            beatTimestamps = beats.sorted()
            lastTriggeredBeatIndex = beatTimestamps.lastIndex(where: { $0 <= currentTime }) ?? -1
        }
        if let newDuration, !hasAudioTrack {
            duration = max(newDuration, scoreNotes.map(\.endTime).max() ?? 0)
        }
        nextScoreNoteIndex = scoreNotes.firstIndex(where: { $0.startTime >= currentTime - 0.01 }) ?? scoreNotes.count
    }

    func auditionPianoNote(midi: Int, velocity: Int = 96, duration: Double = 0.85) {
        MidiScoreSynthEngine.shared.preset = pianoVoice
        let effectiveVol = max(0.55, pianoScoreVolume)
        MidiScoreSynthEngine.shared.volume = effectiveVol
        MidiScoreSynthEngine.shared.triggerNote(midi: midi, velocity: velocity, duration: duration)
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func play() {
        pendingPlayTask?.cancel()
        pendingPlayTask = nil

        // If first-time MP3->PCM cache decode is still finishing (~0.2s), await it and start seamlessly.
        if audioFile == nil, hasAudioTrack, let prep = prepareAudioTask {
            pendingPlayTask = Task { [weak self] in
                await prep.value
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self?.beginPlaybackNow()
                }
            }
            return
        }

        beginPlaybackNow()
    }

    private func beginPlaybackNow() {
        guard audioFile != nil || !scoreNotes.isEmpty || duration > 0 else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let startFrom = max(0, min(max(0, duration - 0.05), lastTrueAudioTime))
            if let file = audioFile {
                if needsTimePitch != isTimePitchConnected {
                    buildGraph(format: file.processingFormat)
                }
                if isGraphBuilt && !engine.isRunning {
                    try engine.start()
                }
                if isTimePitchConnected {
                    timePitch.reset()
                }
                schedule(file: file, fromSeconds: startFrom)
                playerNode.prepare(withFrameCount: 4096)
                playerNode.play()
            } else if isGraphBuilt && !engine.isRunning {
                try engine.start()
            }
            if pianoScoreVolume > 0.01 || !hasAudioTrack {
                MidiScoreSynthEngine.shared.preset = pianoVoice
                MidiScoreSynthEngine.shared.volume = hasAudioTrack ? pianoScoreVolume : max(0.15, pianoScoreVolume)
                MidiScoreSynthEngine.shared.startIfNeeded()
            }
            nextScoreNoteIndex = scoreNotes.firstIndex(where: { $0.startTime >= currentTime - 0.015 }) ?? scoreNotes.count
            lastWallClock = CACurrentMediaTime()
            isPlaying = true
            startTicker()
        } catch {
            isPlaying = false
        }
    }

    func pause() {
        pendingPlayTask?.cancel()
        pendingPlayTask = nil
        if audioFile != nil, isPlaying {
            updateCurrentTimeFromPlayer(allowAutoStop: false)
        }
        if audioFile != nil {
            playerNode.stop()
            if isTimePitchConnected {
                timePitch.reset()
            }
        }
        MidiScoreSynthEngine.shared.allNotesOff()
        isPlaying = false
        tickerTask?.cancel()
        tickerTask = nil
    }

    func stop() {
        pendingPlayTask?.cancel()
        pendingPlayTask = nil
        playerNode.stop()
        clickNode.stop()
        if isTimePitchConnected {
            timePitch.reset()
        }
        MidiScoreSynthEngine.shared.allNotesOff()
        isPlaying = false
        currentTime = 0
        lastTrueAudioTime = 0
        scheduledStartFrame = 0
        lastTriggeredBeatIndex = -1
        nextScoreNoteIndex = 0
        tickerTask?.cancel()
        tickerTask = nil
    }

    func seek(to seconds: Double) {
        pendingPlayTask?.cancel()
        pendingPlayTask = nil
        let clamped = max(0, min(max(duration, 0.1), seconds))
        currentTime = clamped
        lastTrueAudioTime = clamped
        lastTriggeredBeatIndex = beatTimestamps.lastIndex(where: { $0 <= clamped }) ?? -1
        nextScoreNoteIndex = scoreNotes.firstIndex(where: { $0.startTime >= clamped - 0.015 }) ?? scoreNotes.count
        lastWallClock = CACurrentMediaTime()
        MidiScoreSynthEngine.shared.allNotesOff()

        guard let file = audioFile else { return }
        let wasPlaying = isPlaying
        playerNode.stop()
        if isTimePitchConnected {
            timePitch.reset()
        }
        scheduledStartFrame = AVAudioFramePosition(max(0, min(Double(file.length - 1), clamped * fileSampleRate)))
        if wasPlaying {
            if isGraphBuilt && !engine.isRunning {
                try? engine.start()
            }
            schedule(file: file, fromSeconds: clamped)
            playerNode.prepare(withFrameCount: 4096)
            playerNode.play()
        }
    }

    func setLoopPointA() {
        loopStart = currentTime
        if let end = loopEnd, end <= currentTime + 0.4 {
            loopEnd = min(duration, currentTime + 4.0)
        }
        if loopStart != nil && loopEnd != nil {
            isLoopEnabled = true
        }
    }

    func setLoopPointB() {
        let start = loopStart ?? max(0, currentTime - 4.0)
        if currentTime > start + 0.4 {
            loopStart = start
            loopEnd = currentTime
            isLoopEnabled = true
        }
    }

    func clearLoop() {
        loopStart = nil
        loopEnd = nil
        isLoopEnabled = false
    }

    // MARK: - Audio Graph

    private var needsTimePitch: Bool {
        abs(playbackRate - 1.0) >= 0.001 || pitchShiftSemitones != 0
    }

    private func buildGraph(format: AVAudioFormat) {
        if isGraphBuilt {
            engine.stop()
            engine.disconnectNodeOutput(playerNode)
            engine.disconnectNodeOutput(timePitch)
            engine.disconnectNodeOutput(stemEQ)
        } else {
            engine.attach(playerNode)
            engine.attach(timePitch)
            engine.attach(stemEQ)
            engine.attach(clickNode)
            configureStemBands()
            prepareClickBuffer()
            isGraphBuilt = true
        }

        if needsTimePitch {
            engine.connect(playerNode, to: timePitch, format: format)
            engine.connect(timePitch, to: stemEQ, format: format)
            timePitch.bypass = false
            isTimePitchConnected = true
        } else {
            // Disconnect AVAudioUnitTimePitch completely when at 1.0x & 0st: even bypassed,
            // AVAudioUnitTimePitch pulls ~4096 frames (~93ms) ahead of outputNode.
            engine.connect(playerNode, to: stemEQ, format: format)
            isTimePitchConnected = false
        }
        engine.connect(stemEQ, to: engine.mainMixerNode, format: format)
        if let clickFormat = clickBuffer?.format {
            engine.connect(clickNode, to: engine.mainMixerNode, format: clickFormat)
        }
        timePitch.rate = playbackRate
        timePitch.pitch = Float(pitchShiftSemitones * 100)
    }

    private func syncTimePitchRoutingIfNeeded() {
        guard let file = audioFile else { return }
        guard needsTimePitch != isTimePitchConnected else { return }
        let wasPlaying = isPlaying
        if wasPlaying {
            updateCurrentTimeFromPlayer(allowAutoStop: false)
            playerNode.stop()
        }
        buildGraph(format: file.processingFormat)
        applyStemEQ()
        if wasPlaying {
            do {
                try engine.start()
                if isTimePitchConnected {
                    timePitch.reset()
                }
                let resumeAt = max(0, min(max(0, duration - 0.05), lastTrueAudioTime))
                schedule(file: file, fromSeconds: resumeAt)
                playerNode.prepare(withFrameCount: 4096)
                playerNode.play()
            } catch {
                isPlaying = false
            }
        }
    }

    private func ensureClickOnlyGraph() {
        if !isGraphBuilt {
            engine.attach(playerNode)
            engine.attach(timePitch)
            engine.attach(stemEQ)
            engine.attach(clickNode)
            configureStemBands()
            prepareClickBuffer()
            if let clickFormat = clickBuffer?.format {
                engine.connect(clickNode, to: engine.mainMixerNode, format: clickFormat)
            }
            isGraphBuilt = true
        }
    }

    private func configureStemBands() {
        let bassBand = stemEQ.bands[0]
        bassBand.filterType = .lowShelf
        bassBand.frequency = 175
        bassBand.bypass = false

        let otherBand = stemEQ.bands[1]
        otherBand.filterType = .parametric
        otherBand.frequency = 480
        otherBand.bandwidth = 1.4
        otherBand.bypass = false

        let vocalBand = stemEQ.bands[2]
        vocalBand.filterType = .parametric
        vocalBand.frequency = 2100
        vocalBand.bandwidth = 1.3
        vocalBand.bypass = false

        let drumBand = stemEQ.bands[3]
        drumBand.filterType = .highShelf
        drumBand.frequency = 6200
        drumBand.bypass = false
    }

    private func applyStemEQ() {
        let bassGain = stemMixer.effectiveGain(for: .bass)
        let otherGain = stemMixer.effectiveGain(for: .other)
        let vocalGain = stemMixer.effectiveGain(for: .vocals)
        let drumGain = stemMixer.effectiveGain(for: .drums)

        let totalActive = bassGain + otherGain + vocalGain + drumGain
        if totalActive < 0.01 || originalAudioVolume < 0.01 {
            playerNode.volume = 0
            return
        }

        let baseVol = min(1.0, max(0.2, totalActive / 4.0 * 1.15))
        playerNode.volume = baseVol * originalAudioVolume
        stemEQ.bands[0].gain = gainToDecibels(bassGain)
        stemEQ.bands[1].gain = gainToDecibels(otherGain)
        stemEQ.bands[2].gain = gainToDecibels(vocalGain)
        stemEQ.bands[3].gain = gainToDecibels(drumGain)
    }

    private func gainToDecibels(_ gain: Float) -> Float {
        if gain <= 0.02 { return -28.0 }
        return max(-26.0, min(6.0, (gain - 1.0) * 24.0))
    }

    private func schedule(file: AVAudioFile, fromSeconds: Double) {
        let startFrame = AVAudioFramePosition(max(0, min(Double(file.length - 1), fromSeconds * fileSampleRate)))
        let remaining = AVAudioFrameCount(max(0, file.length - startFrame))
        scheduledStartFrame = startFrame
        guard remaining > 0 else { return }
        playerNode.scheduleSegment(
            file,
            startingFrame: startFrame,
            frameCount: remaining,
            at: nil
        )
    }

    // MARK: - Audible Playback Clock

    private func nowHostSeconds() -> Double {
        AVAudioTime.seconds(forHostTime: mach_absolute_time())
    }

    private func totalAudibleOutputLatency() -> Double {
        let session = AVAudioSession.sharedInstance()
        let sessionLatency = session.outputLatency
        let ioBuffer = session.ioBufferDuration
        let nodePresentation = engine.outputNode.presentationLatency
        let graphLatency = stemEQ.latency
            + engine.mainMixerNode.latency
            + engine.outputNode.latency
            + (isTimePitchConnected ? timePitch.latency : 0)
        return max(0, min(1.0, max(sessionLatency, nodePresentation) + ioBuffer + graphLatency))
    }

    private func startTicker() {
        tickerTask?.cancel()
        tickerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard let self, self.isPlaying else { break }
                if self.audioFile != nil {
                    self.updateCurrentTimeFromPlayer()
                } else {
                    self.advanceSymbolicClock()
                }
                self.triggerDueScoreNotes()
                self.checkLoopAndMetronome()
            }
        }
    }

    private func advanceSymbolicClock() {
        let now = CACurrentMediaTime()
        let delta = max(0, min(0.12, now - lastWallClock))
        lastWallClock = now
        let nextTime = currentTime + delta * Double(playbackRate)

        if nextTime >= max(0.2, duration) {
            if isLoopEnabled, let start = loopStart {
                seek(to: start)
            } else {
                stop()
            }
        } else {
            currentTime = nextTime
            lastTrueAudioTime = nextTime
        }
    }

    /// Computes exact audible song time continuously from CoreAudio's rendered player sample counter
    /// minus downstream graph, IO buffer, and speaker/Bluetooth output latency (zero startup jump, zero drift).
    private func updateCurrentTimeFromPlayer(allowAutoStop: Bool = true) {
        guard playerNode.isPlaying,
              let nodeTime = playerNode.lastRenderTime,
              nodeTime.isSampleTimeValid,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime),
              playerTime.isSampleTimeValid,
              playerTime.sampleTime >= 0 else {
            // Audio hardware hasn't rendered sample 0 yet (e.g., cold engine start or Bluetooth wake-up).
            // Hold playhead cleanly at the scheduled start position instead of running ahead of the song.
            return
        }

        let rate = max(1, fileSampleRate)
        let renderedSongSec = Double(scheduledStartFrame + playerTime.sampleTime) / rate
        let nowHost = nowHostSeconds()
        let renderHost = nodeTime.isHostTimeValid ? AVAudioTime.seconds(forHostTime: nodeTime.hostTime) : nowHost
        let hostDelta = max(-0.05, min(0.12, nowHost - renderHost))
        let hwLatency = totalAudibleOutputLatency()
        let timePitchPullAhead = isTimePitchConnected ? (4096.0 / rate) : 0.0

        let rawAudibleSec = renderedSongSec - timePitchPullAhead + (hostDelta - hwLatency) * Double(playbackRate)
        let scheduledStartSec = max(0, Double(scheduledStartFrame) / rate)
        let trueAudioSec = max(scheduledStartSec, rawAudibleSec)

        if trueAudioSec >= duration - 0.03 {
            if allowAutoStop {
                if isLoopEnabled, let start = loopStart {
                    seek(to: start)
                } else {
                    stop()
                }
            } else {
                lastTrueAudioTime = max(0, duration)
                currentTime = max(0, duration)
            }
        } else {
            lastTrueAudioTime = max(0, trueAudioSec)
            let userTrimSec = UserDefaults.standard.double(forKey: Self.syncOffsetMsKey) / 1000.0
            currentTime = max(0, min(duration, lastTrueAudioTime + userTrimSec))
        }
    }

    private func triggerDueScoreNotes() {
        guard pianoScoreVolume > 0.01, !scoreNotes.isEmpty else { return }
        let rate = max(0.35, Double(playbackRate))

        while nextScoreNoteIndex < scoreNotes.count {
            let note = scoreNotes[nextScoreNoteIndex]
            if note.startTime > currentTime + 0.012 { break }
            nextScoreNoteIndex += 1

            // Skip notes far in the past (e.g. after jump).
            guard currentTime - note.startTime < 0.14 else { continue }
            if note.hand == .right && !playRightHand { continue }
            if note.hand == .left && !playLeftHand { continue }

            // Note: ScorePlayableNote already carries song.transposeSemitones from ScoreQuantizer!
            MidiScoreSynthEngine.shared.triggerNote(
                midi: note.midiPitch,
                velocity: note.velocity,
                duration: max(0.14, note.duration / rate)
            )
        }
    }

    private func checkLoopAndMetronome() {
        if isLoopEnabled, let start = loopStart, let end = loopEnd, currentTime >= end {
            seek(to: start)
            return
        }

        if isMetronomeEnabled, !beatTimestamps.isEmpty {
            if let idx = beatTimestamps.lastIndex(where: { $0 <= currentTime }),
               idx > lastTriggeredBeatIndex {
                lastTriggeredBeatIndex = idx
                playMetronomeClick()
            }
        }
    }

    private func prepareClickBuffer() {
        let sr = 44_100.0
        let count = Int(sr * 0.035)
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1),
              let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(count)) else {
            return
        }
        buf.frameLength = AVAudioFrameCount(count)
        let data = buf.floatChannelData![0]
        for i in 0..<count {
            let t = Double(i) / sr
            let env = Float(exp(-t * 95.0))
            data[i] = Float(sin(2.0 * .pi * 1450.0 * t)) * env * 0.35
        }
        clickBuffer = buf
    }

    private func playMetronomeClick() {
        guard let clickBuffer, engine.isRunning else { return }
        clickNode.scheduleBuffer(clickBuffer, at: nil, options: .interrupts)
        if !clickNode.isPlaying {
            clickNode.play()
        }
    }
}
