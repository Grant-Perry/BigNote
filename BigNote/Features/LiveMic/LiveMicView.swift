//
//  LiveMicView.swift
//  BigNote
//

import SwiftData
import SwiftUI

enum LiveMicDisplayMode: String, CaseIterable, Identifiable {
    case chordRoll = "Chord Roll"
    case haloOrb = "Halo Orb"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .chordRoll: "pianokeys"
        case .haloOrb: "circle.dashed.inset.filled"
        }
    }
}

struct LiveMicView: View {
    @Environment(\.modelContext) private var modelContext
    var onSavedSong: (Song) -> Void

    @AppStorage("bignote.leftHanded") private var isLeftHanded = false
    @AppStorage("bignote.preferFlats") private var preferFlats = false
    @AppStorage("bignote.extendedChords") private var extendedChords = true
    @AppStorage(InstrumentPreferences.storageKey) private var enabledInstrumentsRaw = InstrumentPreferences.defaultRawValue
    @AppStorage(InstrumentPreferences.defaultInstrumentKey) private var defaultInstrumentRaw = InstrumentType.piano.rawValue

    @State private var micEngine = LiveMicEngine()
    @State private var displayMode: LiveMicDisplayMode = .chordRoll
    @State private var isLeftPanelCollapsed = false
    @State private var selectedInstrument: InstrumentType = .piano
    @State private var selectedTuning: InstrumentTuning = .pianoStandard
    @State private var capoFret = 0
    @State private var isSavingSession = false
    @State private var saveProgress: Double = 0
    @State private var saveStage = ""

    private let analyzer = AudioFileAnalyzer()

    private var activeAccent: Color {
        micEngine.currentChord.map { BigNotePalette.accent(forPitchClass: $0.root.rawValue) } ?? .bigNoteCoral
    }

    private var liveRollSegments: [ChordRollSegment] {
        micEngine.chordHistory.enumerated().map { idx, item in
            ChordRollSegment(
                id: item.id,
                startTime: item.timestamp,
                endTime: item.timestamp + max(0.65, item.duration),
                barLabel: "#\(idx + 1)",
                symbol: item.symbol,
                bassPitchClass: item.bassPitchClass,
                midiNotes: item.activeMidiNotes
            )
        }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let isLandscape = geo.size.width > geo.size.height

                ZStack {
                    BigNoteSceneBackground(accent: activeAccent, secondaryAccent: .bigNoteViolet)

                    if isLandscape {
                        landscapeStudioLayout(size: geo.size)
                    } else {
                        portraitStudioLayout
                    }
                }
            }
            .navigationTitle("Live Mic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .onAppear {
                micEngine.extendedVocabulary = extendedChords
                let enabled = InstrumentPreferences.enabledInstruments(from: enabledInstrumentsRaw)
                if let pref = InstrumentType(rawValue: defaultInstrumentRaw), enabled.contains(pref) {
                    selectedInstrument = pref
                    selectedTuning = pref.defaultTuning
                } else if let first = enabled.first {
                    selectedInstrument = first
                    selectedTuning = first.defaultTuning
                }
            }
            .onChange(of: extendedChords) { _, newValue in
                micEngine.extendedVocabulary = newValue
            }
            .onDisappear {
                micEngine.stop()
            }
            .overlay {
                if isSavingSession {
                    ZStack {
                        Color.black.opacity(0.55).ignoresSafeArea()
                        VStack(spacing: 12) {
                            ProgressView(value: saveProgress)
                                .tint(.bigNoteGold)
                                .frame(width: 220)
                            Text(saveStage.isEmpty ? "Transcribing every note & chord…" : saveStage)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                            Text("\(Int((saveProgress * 100).rounded()))%")
                                .font(.caption.monospacedDigit().weight(.heavy))
                                .foregroundStyle(Color.bigNoteGold)
                        }
                        .padding(22)
                        .glassCard(accent: .bigNoteGold, cornerRadius: 22, padding: 8)
                    }
                }
            }
        }
    }

    // MARK: - Portrait Layout

    private var portraitStudioLayout: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Header: Listen control + Chord Roll / Halo Orb switcher + Siri Circle-i.
                HStack(spacing: 8) {
                    listenTogglePill

                    Spacer(minLength: 6)

                    GlassEffectContainer(spacing: 6) {
                        HStack(spacing: 6) {
                            ForEach(LiveMicDisplayMode.allCases) { mode in
                                let selected = mode == displayMode
                                Button {
                                    withAnimation(.snappy(duration: 0.24)) {
                                        displayMode = mode
                                    }
                                } label: {
                                    Label(mode.rawValue, systemImage: mode.systemImage)
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(selected ? Color.bigNoteObsidian : .white.opacity(0.88))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background {
                                            if selected {
                                                Capsule().fill(activeAccent)
                                            }
                                        }
                                        .liquidGlassChrome(in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    InfoCircleButton(topic: .liveMic)
                }

                if let error = micEngine.errorMessage {
                    Text(error)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.bigNoteCoral)
                        .multilineTextAlignment(.center)
                        .padding(10)
                        .shadedGlass(cornerRadius: 12, accent: .bigNoteCoral)
                }

                if displayMode == .chordRoll {
                    // Compact Live Chord + Left-Hand Readout Card above the Scrolling Piano Roll.
                    liveReadoutCard

                    ScrollingChordPianoRollView(
                        segments: liveRollSegments,
                        currentTime: micEngine.elapsedSeconds,
                        totalDuration: max(8, micEngine.elapsedSeconds),
                        activeSegmentID: liveRollSegments.last?.id,
                        preferFlats: preferFlats,
                        isLiveMode: true,
                        barDuration: 2.4,
                        visibleBars: 3.0,
                        rollHeight: 158,
                        onTapSegment: { seg in
                            ChordSynthPlayer.shared.play(midiNotes: seg.midiNotes)
                        }
                    )
                } else {
                    // Upgraded Halo Orb (now includes Top Chord + Bottom / LH Bass Note!).
                    VStack(spacing: 12) {
                        ChromaHaloVisualizer(
                            chromaBins: micEngine.chromaBins,
                            currentChord: micEngine.currentChord,
                            bassPitchClass: micEngine.currentBassPitchClass,
                            inputLevel: micEngine.inputLevel,
                            isListening: micEngine.isListening,
                            preferFlats: preferFlats,
                            size: 272
                        ) {
                            Task { await micEngine.toggleListening() }
                        }

                        sessionActionButtons
                    }
                    .glassCard(accent: activeAccent, cornerRadius: 26, padding: 16)
                }

                if displayMode == .chordRoll && (!micEngine.chordHistory.isEmpty || micEngine.hasRecordedAudio) {
                    sessionActionButtons
                }

                // Real-time instrument voicing diagram (with Gold LH Bass + Cyan RH on Piano!).
                InstrumentVoicingDeck(
                    chord: micEngine.currentChord ?? ChordSymbol(root: .c, quality: .major, bass: nil),
                    bassPitchClass: micEngine.currentBassPitchClass ?? micEngine.currentChord?.effectiveBass,
                    selectedInstrument: $selectedInstrument,
                    selectedTuning: $selectedTuning,
                    capoFret: $capoFret,
                    isLeftHanded: isLeftHanded,
                    preferFlats: preferFlats,
                    smartCapoRecommendation: nil
                )
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 72)
        }
    }

    // MARK: - Landscape Widescreen Studio Layout (with Collapsible Left Panel!)

    private func landscapeStudioLayout(size: CGSize) -> some View {
        HStack(alignment: .top, spacing: isLeftPanelCollapsed ? 0 : 14) {
            if !isLeftPanelCollapsed {
                // Left column: Halo Orb + LH Bass + Listen & compact Save/Clear controls.
                VStack(spacing: 10) {
                    HStack(spacing: 6) {
                        listenTogglePill
                        Spacer(minLength: 4)
                        InfoCircleButton(topic: .liveMic)
                        Button {
                            withAnimation(.snappy(duration: 0.28)) {
                                isLeftPanelCollapsed = true
                            }
                        } label: {
                            Image(systemName: "sidebar.left")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 28, height: 28)
                                .shadedGlass(cornerRadius: 9, accent: activeAccent)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Collapse Left Panel")
                    }

                    ChromaHaloVisualizer(
                        chromaBins: micEngine.chromaBins,
                        currentChord: micEngine.currentChord,
                        bassPitchClass: micEngine.currentBassPitchClass,
                        inputLevel: micEngine.inputLevel,
                        isListening: micEngine.isListening,
                        preferFlats: preferFlats,
                        size: min(195, size.height * 0.54)
                    ) {
                        Task { await micEngine.toggleListening() }
                    }

                    if !micEngine.chordHistory.isEmpty || micEngine.hasRecordedAudio {
                        compactSessionActionButtons
                    }

                    if let error = micEngine.errorMessage {
                        Text(error)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.bigNoteCoral)
                            .multilineTextAlignment(.center)
                    }

                    Spacer(minLength: 0)
                }
                .padding(12)
                .frame(width: max(250, size.width * 0.34))
                .glassCard(accent: activeAccent, cornerRadius: 24, padding: 4)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }

            // Right (or Full-Screen!) Widescreen Chord Roll + Instrument Voicing Deck.
            ScrollView {
                VStack(spacing: 12) {
                    ScrollingChordPianoRollView(
                        segments: liveRollSegments,
                        currentTime: micEngine.elapsedSeconds,
                        totalDuration: max(10, micEngine.elapsedSeconds),
                        activeSegmentID: liveRollSegments.last?.id,
                        preferFlats: preferFlats,
                        isLiveMode: true,
                        isLandscape: true,
                        isFullScreenRoll: isLeftPanelCollapsed,
                        barDuration: 2.4,
                        visibleBars: isLeftPanelCollapsed ? 4.0 : 3.2,
                        rollHeight: isLeftPanelCollapsed ? max(165, size.height - 205) : 148,
                        onToggleFullScreen: {
                            withAnimation(.snappy(duration: 0.28)) {
                                isLeftPanelCollapsed.toggle()
                            }
                        },
                        onTapSegment: { seg in
                            ChordSynthPlayer.shared.play(midiNotes: seg.midiNotes)
                        }
                    ) {
                        if isLeftPanelCollapsed {
                            HStack(spacing: 6) {
                                listenTogglePill
                                if !micEngine.chordHistory.isEmpty || micEngine.hasRecordedAudio {
                                    Button("Save", systemImage: "square.and.arrow.down.fill") {
                                        Task { await saveLiveSession() }
                                    }
                                    .labelStyle(.iconOnly)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.bigNoteGold)
                                    .frame(width: 28, height: 26)
                                    .shadedGlass(cornerRadius: 8, accent: .bigNoteGold)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    InstrumentVoicingDeck(
                        chord: micEngine.currentChord ?? ChordSymbol(root: .c, quality: .major, bass: nil),
                        bassPitchClass: micEngine.currentBassPitchClass ?? micEngine.currentChord?.effectiveBass,
                        selectedInstrument: $selectedInstrument,
                        selectedTuning: $selectedTuning,
                        capoFret: $capoFret,
                        isLeftHanded: isLeftHanded,
                        preferFlats: preferFlats,
                        smartCapoRecommendation: nil
                    )
                }
                .padding(.bottom, 64)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .animation(.snappy(duration: 0.28), value: isLeftPanelCollapsed)
    }

    // MARK: - Shared Controls

    private var listenTogglePill: some View {
        Button {
            Task { await micEngine.toggleListening() }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: micEngine.isListening ? "stop.circle.fill" : "mic.fill")
                    .font(.subheadline.weight(.bold))
                Text(micEngine.isListening ? "Stop • \(formatElapsed(micEngine.elapsedSeconds))" : "Listen")
                    .font(.caption.monospacedDigit().weight(.heavy))
            }
            .foregroundStyle(micEngine.isListening ? .white : Color.bigNoteObsidian)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background {
                Capsule().fill(micEngine.isListening ? Color.bigNoteCoral : Color.bigNoteMint)
            }
            .liquidGlassChrome(in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var liveReadoutCard: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(micEngine.isListening ? "DETECTED CHORD (TOP / LH)" : "LIVE STUDIO ROLL")
                    .font(.caption2.weight(.heavy))
                    .tracking(1.0)
                    .foregroundStyle(activeAccent)

                if let chord = micEngine.currentChord {
                    let topName = chord.root.displayName(preferFlats: preferFlats) + chord.quality.displaySuffix
                    let bass = (micEngine.currentBassPitchClass ?? chord.effectiveBass).displayName(preferFlats: preferFlats)

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(topName)
                            .font(.system(size: 40, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text("/ \(bass)")
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color.bigNoteGold)
                    }
                } else {
                    Text(micEngine.isListening ? "Play a chord…" : "Tap Listen to start")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white.opacity(0.65))
                }
            }

            Spacer()

            // Dedicated Bottom / Left-Hand Bass Well + Live Input Meter.
            VStack(alignment: .trailing, spacing: 6) {
                let lhName = (micEngine.currentBassPitchClass ?? micEngine.currentChord?.effectiveBass)?
                    .displayName(preferFlats: preferFlats) ?? "—"
                VStack(spacing: 2) {
                    Text("LH BASS")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(Color.bigNoteGold.opacity(0.85))
                    Text(lhName)
                        .font(.title2.weight(.black))
                        .foregroundStyle(Color.bigNoteGold)
                }
                .frame(width: 72, height: 52)
                .shadedGlass(cornerRadius: 14, isFocused: micEngine.isListening, accent: .bigNoteGold)

                if micEngine.isListening {
                    HStack(spacing: 2.5) {
                        ForEach(0..<8, id: \.self) { idx in
                            let threshold = Float(idx + 1) / 8.5
                            let lit = micEngine.inputLevel >= threshold
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(lit ? (idx >= 6 ? Color.bigNoteGold : Color.bigNoteMint) : Color.white.opacity(0.16))
                                .frame(width: 4, height: CGFloat(5.0 + Double(idx) * 1.1))
                        }
                    }
                    .frame(width: 72, alignment: .center)
                    .accessibilityLabel("Microphone input level")
                }
            }
        }
        .glassCard(accent: activeAccent, cornerRadius: 22, padding: 14)
    }

    private var sessionActionButtons: some View {
        HStack(spacing: 10) {
            ShadedGlassButton(
                title: "Save & Transcribe",
                systemImage: "square.and.arrow.down.fill",
                isEnabled: !isSavingSession,
                accent: .bigNoteGold
            ) {
                Task { await saveLiveSession() }
            }

            ShadedGlassButton(
                title: "Clear Roll",
                systemImage: "trash",
                isEnabled: !isSavingSession,
                accent: .bigNoteCoral
            ) {
                micEngine.stop()
                micEngine.discardUnsavedRecording()
                micEngine.chordHistory.removeAll()
                micEngine.currentChord = nil
                micEngine.currentBassPitchClass = nil
            }
        }
    }

    private var compactSessionActionButtons: some View {
        HStack(spacing: 8) {
            ShadedGlassButton(
                title: "Save",
                systemImage: "square.and.arrow.down.fill",
                isEnabled: !isSavingSession,
                accent: .bigNoteGold
            ) {
                Task { await saveLiveSession() }
            }

            ShadedGlassButton(
                title: "Clear",
                systemImage: "trash",
                isEnabled: !isSavingSession,
                accent: .bigNoteCoral
            ) {
                micEngine.stop()
                micEngine.discardUnsavedRecording()
                micEngine.chordHistory.removeAll()
                micEngine.currentChord = nil
                micEngine.currentBassPitchClass = nil
            }
        }
    }

    private func saveLiveSession() async {
        let items = micEngine.chordHistory
        guard !items.isEmpty || micEngine.hasRecordedAudio else { return }

        isSavingSession = true
        saveProgress = 0.06
        saveStage = "Saving live audio recording…"
        defer { isSavingSession = false }

        let recordedFileName = micEngine.finalizeRecordingFileName()
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d • h:mm a"
        let title = "Live Jam • \(formatter.string(from: Date()))"

        // Analyze the REAL recorded microphone WAV so every individual melody note,
        // passing tone, arpeggio, beat, key, and waveform is captured faithfully!
        if let fileName = recordedFileName {
            let wavURL = SongAudioStorage.fileURL(for: fileName)
            if let result = try? await analyzer.analyze(
                url: wavURL,
                extendedChords: extendedChords
            ) { progress, stage in
                Task { @MainActor in
                    self.saveProgress = progress
                    self.saveStage = stage
                }
            } {
                let song = Song(
                    title: title,
                    artist: "Live Recording",
                    duration: result.duration,
                    bpm: result.bpm,
                    timeSignatureNumerator: result.timeSignatureNumerator,
                    detectedKeyRoot: result.keyRoot,
                    detectedKeyIsMinor: result.keyIsMinor,
                    sourceType: .liveMic,
                    audioFileName: fileName,
                    waveformSamples: result.waveformSamples,
                    colorSeed: result.keyRoot.rawValue
                )

                for c in result.chords {
                    song.chords.append(
                        ChordEvent(
                            startTime: c.startTime,
                            endTime: c.endTime,
                            barIndex: c.barIndex,
                            beatInBar: c.beatInBar,
                            symbol: c.symbol,
                            confidence: c.confidence
                        )
                    )
                }
                for b in result.beats {
                    song.beats.append(
                        BeatMarker(
                            timestamp: b.timestamp,
                            barIndex: b.barIndex,
                            beatInBar: b.beatInBar,
                            isDownbeat: b.isDownbeat
                        )
                    )
                }
                for n in result.midiNotes {
                    song.midiNotes.append(
                        MidiNoteEvent(
                            midiPitch: n.midiPitch,
                            startTime: n.startTime,
                            duration: n.duration,
                            velocity: n.velocity,
                            handRaw: n.handRaw
                        )
                    )
                }

                modelContext.insert(song)
                try? modelContext.save()
                onSavedSong(song)
                return
            }
        }

        // Fallback if no audio file was captured (e.g. simulator without audio input).
        guard !items.isEmpty else { return }
        let song = Song(
            title: title,
            artist: "Live Microphone Capture",
            duration: max(4.0, (items.last?.timestamp ?? 4.0) + (items.last?.duration ?? 2.0)),
            bpm: 100,
            detectedKeyRoot: items.first?.symbol.root ?? .c,
            detectedKeyIsMinor: items.first?.symbol.quality.isMinorFamily ?? false,
            sourceType: .liveMic,
            audioFileName: recordedFileName,
            colorSeed: (items.first?.symbol.root.rawValue ?? 0)
        )

        for (index, item) in items.enumerated() {
            let end = index + 1 < items.count ? items[index + 1].timestamp : item.timestamp + max(1.0, item.duration)
            song.chords.append(
                ChordEvent(
                    startTime: item.timestamp,
                    endTime: max(item.timestamp + 0.5, end),
                    barIndex: index + 1,
                    beatInBar: 1,
                    symbol: item.symbol,
                    confidence: item.confidence
                )
            )
            for midi in item.activeMidiNotes {
                song.midiNotes.append(
                    MidiNoteEvent(
                        midiPitch: midi,
                        startTime: item.timestamp,
                        duration: max(0.4, end - item.timestamp),
                        velocity: 92
                    )
                )
            }
        }

        modelContext.insert(song)
        try? modelContext.save()
        onSavedSong(song)
    }

    private func formatElapsed(_ sec: Double) -> String {
        let s = max(0, Int(sec.rounded(.down)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
