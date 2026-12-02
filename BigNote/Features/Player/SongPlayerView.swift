//
//  SongPlayerView.swift
//  BigNote
//

import SwiftData
import SwiftUI

enum StudioDeckTab: String, CaseIterable, Identifiable {
    case stage = "Stage"
    case score = "Score"
    case stems = "Stems"
    case lyrics = "Lyrics"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .stage: "guitars.fill"
        case .score: "music.pages.fill"
        case .stems: "slider.vertical.3"
        case .lyrics: "quote.bubble.fill"
        }
    }
}

struct SongPlayerView: View {
    @Bindable var song: Song
    var initialTab: StudioDeckTab? = nil

    @Environment(\.modelContext) private var modelContext

    @AppStorage("bignote.preferFlats") private var preferFlats = false
    @AppStorage("bignote.leftHanded") private var isLeftHanded = false
    @AppStorage("bignote.extendedChords") private var extendedChords = true
    @AppStorage(InstrumentPreferences.storageKey) private var enabledInstrumentsRaw = InstrumentPreferences.defaultRawValue
    @AppStorage(InstrumentPreferences.defaultInstrumentKey) private var defaultInstrumentRaw = InstrumentType.piano.rawValue
    @AppStorage(PianoVoicePreset.storageKey) private var defaultPianoVoiceRaw = PianoVoicePreset.concertGrand.rawValue

    @State private var player = AudioPlaybackEngine()
    @State private var activeTab: StudioDeckTab = .stage
    @State private var isLeftPanelCollapsed = false
    @State private var selectedInstrument: InstrumentType = .piano
    @State private var selectedTuning: InstrumentTuning = .pianoStandard
    @State private var editingChord: ChordEvent?
    @State private var showScoreEditor = false
    @State private var showExportSheet = false
    @State private var isTranscribingLyrics = false
    @State private var isReanalyzing = false
    @State private var cachedScore: QuantizedPianoScore?
    @State private var scoreRevision = 0

    private let analyzer = AudioFileAnalyzer()

    private var sortedChords: [ChordEvent] { song.sortedChords }
    private var sortedBeats: [BeatMarker] { song.sortedBeats }
    private var sortedLyrics: [LyricLine] { song.sortedLyrics }
    private var sortedMidi: [MidiNoteEvent] { song.sortedMidiNotes }

    private var activeChordEvent: ChordEvent? {
        sortedChords.last(where: { $0.startTime <= player.currentTime + 0.015 }) ?? sortedChords.first
    }

    private var activeRollSegmentID: UUID? {
        if player.isPlaying, let first = sortedChords.first, player.currentTime + 0.015 < first.startTime {
            return nil
        }
        return activeChordEvent?.id
    }

    private var canReanalyzeAudio: Bool {
        song.audioFileURL != nil && song.sourceType != .studioDemo
    }

    private var nextChordSymbol: ChordSymbol? {
        guard let active = activeChordEvent,
              let idx = sortedChords.firstIndex(where: { $0.id == active.id }),
              idx + 1 < sortedChords.count else {
            return nil
        }
        return sortedChords[idx + 1].symbol.transposed(by: song.transposeSemitones)
    }

    private var currentBeatInfo: (bar: Int, beat: Int) {
        if let beat = sortedBeats.last(where: { $0.timestamp <= player.currentTime + 0.015 }) {
            return (beat.barIndex, beat.beatInBar)
        }
        return (activeChordEvent?.barIndex ?? 1, 1)
    }

    private var activeChordSymbol: ChordSymbol? {
        activeChordEvent?.symbol.transposed(by: song.transposeSemitones)
    }

    private var activeAccent: Color {
        if let root = activeChordSymbol?.root {
            return BigNotePalette.accent(forPitchClass: root.rawValue)
        }
        return BigNotePalette.accent(forPitchClass: song.colorSeed)
    }

    private var smartCapo: CapoRecommendation {
        let symbols = sortedChords.map { $0.symbol.transposed(by: song.transposeSemitones) }
        return SmartCapoSolver.recommend(for: symbols, tuning: selectedTuning)
    }

    private var rollSegments: [ChordRollSegment] {
        sortedChords.map { event in
            let transposed = event.symbol.transposed(by: song.transposeSemitones)
            let displayed = song.preferredCapo > 0 ? transposed.shapeForCapo(song.preferredCapo) : transposed
            let bassMidi = 36 + displayed.effectiveBass.rawValue
            let upperNotes = displayed.auditionMidiNotes().map { $0 < 48 ? $0 + 12 : $0 }
            let combined = Array(Set([bassMidi] + upperNotes)).sorted()

            return ChordRollSegment(
                id: event.id,
                startTime: event.startTime,
                endTime: max(event.startTime + 0.5, event.endTime),
                barLabel: "BAR \(event.barIndex)",
                symbol: displayed,
                bassPitchClass: displayed.effectiveBass,
                midiNotes: combined
            )
        }
    }

    private var activeScore: QuantizedPianoScore {
        cachedScore ?? buildQuantizedScore()
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height

            ZStack(alignment: .bottom) {
                BigNoteSceneBackground(accent: activeAccent, secondaryAccent: .bigNoteViolet)

                if isLandscape {
                    landscapePlayerLayout(size: geo.size)
                } else {
                    portraitPlayerLayout
                }
            }
        }
        .navigationTitle(song.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if canReanalyzeAudio {
                    Button {
                        Task { await reanalyzeSongTiming() }
                    } label: {
                        if isReanalyzing {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.bigNoteCyan)
                        } else {
                            Image(systemName: "arrow.trianglehead.2.clockwise")
                                .foregroundStyle(Color.bigNoteCyan)
                        }
                    }
                    .disabled(isReanalyzing)
                    .accessibilityLabel("Re-analyze Timing and Chords")
                }

                Button {
                    song.isFavorite.toggle()
                    try? modelContext.save()
                } label: {
                    Image(systemName: song.isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(song.isFavorite ? Color.bigNoteCoral : .white)
                }
                .accessibilityLabel(song.isFavorite ? "Unfavorite Song" : "Favorite Song")

                Button("Export", systemImage: "square.and.arrow.up") {
                    showExportSheet = true
                }
            }
        }
        .onAppear {
            if let initialTab {
                activeTab = initialTab
            } else if song.sourceType == .midiFile || song.sourceType == .musicXML || song.sourceType == .scoreLibrary {
                activeTab = .score
            }

            let enabled = InstrumentPreferences.enabledInstruments(from: enabledInstrumentsRaw)
            if let preferred = InstrumentType(rawValue: defaultInstrumentRaw), enabled.contains(preferred) {
                selectedInstrument = preferred
                selectedTuning = preferred.defaultTuning
            } else if let first = enabled.first {
                selectedInstrument = first
                selectedTuning = first.defaultTuning
            }

            player.pianoVoice = PianoVoicePreset(rawValue: defaultPianoVoiceRaw) ?? .concertGrand
            player.pitchShiftSemitones = song.transposeSemitones

            let builtScore = buildQuantizedScore()
            cachedScore = builtScore
            player.load(
                url: song.audioFileURL,
                fallbackDuration: max(song.duration, builtScore.totalDuration),
                beats: sortedBeats.map(\.timestamp),
                scoreNotes: builtScore.playableNotes
            )
            song.lastPlayedAt = Date()
        }
        .onChange(of: song.transposeSemitones) { _, newValue in
            player.pitchShiftSemitones = newValue
            refreshQuantizedScore()
            try? modelContext.save()
        }
        .onChange(of: scoreRevision) {
            refreshQuantizedScore()
        }
        .onDisappear {
            player.pause()
        }
        .sheet(item: $editingChord) { event in
            ChordEditorSheet(event: event) { updatedSymbol in
                event.symbol = updatedSymbol
                event.isUserEdited = true
                try? modelContext.save()
                scoreRevision += 1
            }
        }
        .sheet(isPresented: $showScoreEditor) {
            ScoreEditorSheet(
                initialNumerator: song.timeSignatureNumerator,
                initialDenominator: song.timeSignatureDenominator,
                initialKeyRoot: song.detectedKeyRoot,
                initialKeyIsMinor: song.detectedKeyIsMinor,
                initialBPM: song.bpm
            ) { newNum, newDen, newKey, newMinor, newBPM in
                ScoreGridRebuilder.applyCorrections(
                    to: song,
                    timeSignatureNumerator: newNum,
                    timeSignatureDenominator: newDen,
                    keyRoot: newKey,
                    keyIsMinor: newMinor,
                    bpm: newBPM
                )
                try? modelContext.save()
                scoreRevision += 1
            }
        }
        .sheet(isPresented: $showExportSheet) {
            ExportSheetView(
                song: song,
                quantizedScore: activeScore,
                playbackRate: player.playbackRate,
                pitchSemitones: song.transposeSemitones,
                stemMixer: player.stemMixer
            )
        }
    }

    // MARK: - Score Caching

    private func buildQuantizedScore() -> QuantizedPianoScore {
        let extractedNotes = sortedMidi.map {
            ExtractedMidiNote(
                midiPitch: $0.midiPitch,
                startTime: $0.startTime,
                duration: $0.duration,
                velocity: $0.velocity,
                handRaw: $0.handRaw
            )
        }
        let chordTuples = sortedChords.map { ($0.startTime, $0.endTime, $0.symbol) }
        return ScoreQuantizer.buildScore(
            title: song.title,
            artist: song.artist,
            bpm: song.bpm,
            timeSignatureNumerator: song.timeSignatureNumerator,
            timeSignatureDenominator: song.timeSignatureDenominator,
            keyRoot: song.detectedKeyRoot,
            keyIsMinor: song.detectedKeyIsMinor,
            transposeSemitones: song.transposeSemitones,
            duration: max(song.duration, player.duration),
            midiNotes: extractedNotes,
            chords: chordTuples
        )
    }

    private func refreshQuantizedScore() {
        let rebuilt = buildQuantizedScore()
        cachedScore = rebuilt
        player.updateScoreNotes(
            rebuilt.playableNotes,
            beats: sortedBeats.map(\.timestamp),
            duration: max(song.duration, rebuilt.totalDuration)
        )
    }

    // MARK: - Portrait Layout

    private var portraitPlayerLayout: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 16) {
                    heroStage(compact: false)
                    waveformScrubber
                    modeSwitcherBar
                    deckBody(isLandscape: false)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 108)
            }

            transportDock
                .padding(.bottom, 14)
        }
    }

    // MARK: - Landscape Widescreen Studio Console (with Collapsible Left Panel!)

    private func landscapePlayerLayout(size: CGSize) -> some View {
        HStack(alignment: .top, spacing: isLeftPanelCollapsed ? 0 : 14) {
            if !isLeftPanelCollapsed {
                VStack(spacing: 12) {
                    heroStage(compact: true)
                    waveformScrubber
                    Spacer(minLength: 4)
                    transportDock
                }
                .frame(width: max(300, size.width * 0.38))
                .padding(.bottom, 10)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }

            ScrollView {
                VStack(spacing: 14) {
                    modeSwitcherBar
                    deckBody(isLandscape: true, availableHeight: size.height)
                }
                .padding(.bottom, 24)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .animation(.snappy(duration: 0.28), value: isLeftPanelCollapsed)
    }

    // MARK: - Modular Sections

    private func heroStage(compact: Bool) -> some View {
        HeroChordStageView(
            activeChord: activeChordSymbol,
            nextChord: nextChordSymbol,
            barNumber: currentBeatInfo.bar,
            beatInBar: currentBeatInfo.beat,
            beatsPerBar: song.timeSignatureNumerator,
            confidence: activeChordEvent?.confidence ?? 0.92,
            keyDisplay: song.keyDisplayString,
            bpm: song.bpm * Double(player.playbackRate),
            capoFret: song.preferredCapo,
            preferFlats: preferFlats,
            isCompactLandscape: compact
        ) {
            if let chord = activeChordSymbol {
                ChordSynthPlayer.shared.play(midiNotes: chord.auditionMidiNotes())
            }
        }
    }

    private var waveformScrubber: some View {
        WaveformScrubberView(
            samples: song.waveformSamples,
            currentTime: player.currentTime,
            duration: max(song.duration, player.duration),
            loopStart: player.loopStart,
            loopEnd: player.loopEnd,
            isLoopEnabled: player.isLoopEnabled,
            accent: activeAccent
        ) { newTime in
            player.seek(to: newTime)
        }
    }

    private var modeSwitcherBar: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(StudioDeckTab.allCases) { tab in
                    let isSelected = tab == activeTab
                    Button {
                        withAnimation(.snappy(duration: 0.24)) {
                            activeTab = tab
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.systemImage)
                                .font(.caption.weight(.bold))
                            Text(tab.rawValue)
                                .font(.caption.weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .foregroundStyle(isSelected ? Color.bigNoteObsidian : .white.opacity(0.88))
                        .background {
                            if isSelected {
                                Capsule().fill(activeAccent)
                            }
                        }
                        .liquidGlassChrome(in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func deckBody(isLandscape: Bool, availableHeight: CGFloat = 400) -> some View {
        switch activeTab {
        case .stage:
            let songBarDuration = (60.0 / max(45.0, song.bpm)) * Double(max(1, song.timeSignatureNumerator))
            let downbeats = sortedBeats.filter(\.isDownbeat).map(\.timestamp)
            ScrollingChordPianoRollView(
                segments: rollSegments,
                currentTime: player.currentTime,
                totalDuration: max(song.duration, player.duration),
                activeSegmentID: activeRollSegmentID,
                preferFlats: preferFlats,
                isLiveMode: false,
                isLandscape: isLandscape,
                isFullScreenRoll: isLandscape && isLeftPanelCollapsed,
                barDuration: songBarDuration,
                downbeatTimestamps: downbeats,
                visibleBars: (isLandscape && isLeftPanelCollapsed) ? 4.0 : (isLandscape ? 3.5 : 2.8),
                rollHeight: (isLandscape && isLeftPanelCollapsed) ? max(165, availableHeight - 210) : (isLandscape ? 148 : 138),
                onToggleFullScreen: isLandscape ? {
                    withAnimation(.snappy(duration: 0.28)) {
                        isLeftPanelCollapsed.toggle()
                    }
                } : nil,
                onTapSegment: { seg in
                    player.seek(to: seg.startTime)
                    if !player.isPlaying {
                        ChordSynthPlayer.shared.play(midiNotes: seg.midiNotes)
                    }
                },
                onLongPressSegment: { seg in
                    if let matching = sortedChords.first(where: { $0.id == seg.id }) {
                        editingChord = matching
                    }
                }
            ) {
                if isLandscape && isLeftPanelCollapsed {
                    Button(player.isPlaying ? "Pause" : "Play", systemImage: player.isPlaying ? "pause.fill" : "play.fill") {
                        player.togglePlayPause()
                    }
                    .labelStyle(.iconOnly)
                    .font(.caption.weight(.black))
                    .foregroundStyle(Color.bigNoteObsidian)
                    .frame(width: 30, height: 26)
                    .background(Capsule().fill(activeAccent))
                    .buttonStyle(.plain)
                }
            }

            if let chord = activeChordSymbol {
                InstrumentVoicingDeck(
                    chord: chord,
                    bassPitchClass: chord.effectiveBass,
                    selectedInstrument: $selectedInstrument,
                    selectedTuning: $selectedTuning,
                    capoFret: $song.preferredCapo,
                    isLeftHanded: isLeftHanded,
                    preferFlats: preferFlats,
                    smartCapoRecommendation: smartCapo
                )
            }

            ChordTimelineGridView(
                chords: sortedChords,
                activeChordID: activeChordEvent?.id,
                transposeSemitones: song.transposeSemitones,
                capoFret: song.preferredCapo,
                preferFlats: preferFlats,
                isLandscape: isLandscape,
                onSelectChord: { event in
                    player.seek(to: event.startTime)
                    let transposed = event.symbol.transposed(by: song.transposeSemitones)
                    if !player.isPlaying {
                        ChordSynthPlayer.shared.play(midiNotes: transposed.auditionMidiNotes())
                    }
                },
                onEditChord: { event in
                    editingChord = event
                }
            )

            PracticeControlsCard(
                playbackRate: $player.playbackRate,
                pitchShiftSemitones: $song.transposeSemitones,
                isMetronomeEnabled: $player.isMetronomeEnabled,
                isLoopEnabled: player.isLoopEnabled,
                hasLoopPoints: player.loopStart != nil || player.loopEnd != nil,
                onSetA: { player.setLoopPointA() },
                onSetB: { player.setLoopPointB() },
                onClearLoop: { player.clearLoop() }
            )

        case .score:
            PianoInkStudioView(
                song: song,
                score: activeScore,
                player: player,
                isLandscape: isLandscape,
                isFullScreen: isLandscape && isLeftPanelCollapsed,
                availableHeight: availableHeight,
                onToggleFullScreen: isLandscape ? {
                    withAnimation(.snappy(duration: 0.28)) {
                        isLeftPanelCollapsed.toggle()
                    }
                } : nil,
                onEditScore: { showScoreEditor = true },
                onExport: { showExportSheet = true },
                onTransposeChange: { newSemi in
                    song.transposeSemitones = newSemi
                }
            )

        case .stems:
            StemMixerView(mixer: $player.stemMixer, isLandscape: isLandscape) {
                showExportSheet = true
            }

        case .lyrics:
            SyncedLyricsView(
                lyrics: sortedLyrics,
                currentTime: player.currentTime,
                isTranscribing: isTranscribingLyrics,
                onSeek: { player.seek(to: $0) },
                onTranscribe: { Task { await runLyricsTranscription() } },
                onAddLyric: { time, text in
                    let line = LyricLine(startTime: time, endTime: time + 3.0, text: text)
                    song.lyrics.append(line)
                    try? modelContext.save()
                }
            )
        }
    }

    private var transportDock: some View {
        TransportDockView(
            isPlaying: player.isPlaying,
            isLoopEnabled: player.isLoopEnabled,
            accent: activeAccent,
            onSkipBack: { jumpBar(delta: -1) },
            onTogglePlay: { player.togglePlayPause() },
            onSkipForward: { jumpBar(delta: 1) },
            onToggleLoop: { toggleSmartLoop() }
        )
    }

    private func jumpBar(delta: Int) {
        if activeTab == .score, !activeScore.measures.isEmpty {
            let measures = activeScore.measures
            if let idx = measures.lastIndex(where: { $0.startTime <= player.currentTime + 0.05 }) {
                let target = max(0, min(measures.count - 1, idx + delta))
                player.seek(to: measures[target].startTime)
            } else {
                player.seek(to: 0)
            }
            return
        }

        guard !sortedChords.isEmpty else { return }
        if let active = activeChordEvent,
           let idx = sortedChords.firstIndex(where: { $0.id == active.id }) {
            let target = max(0, min(sortedChords.count - 1, idx + delta))
            player.seek(to: sortedChords[target].startTime)
        } else {
            player.seek(to: 0)
        }
    }

    private func toggleSmartLoop() {
        if player.isLoopEnabled {
            player.clearLoop()
        } else if activeTab == .score,
                  let mIdx = activeScore.measures.lastIndex(where: { $0.startTime <= player.currentTime + 0.05 }) {
            let start = activeScore.measures[mIdx].startTime
            let endIdx = min(activeScore.measures.count - 1, mIdx + 1)
            let end = activeScore.measures[endIdx].endTime
            player.loopStart = start
            player.loopEnd = max(start + 1.5, end)
            player.isLoopEnabled = true
        } else if let active = activeChordEvent {
            let start = active.startTime
            let idx = sortedChords.firstIndex(where: { $0.id == active.id }) ?? 0
            let endIdx = min(sortedChords.count - 1, idx + 1)
            let end = sortedChords[endIdx].endTime
            player.loopStart = start
            player.loopEnd = max(start + 1.5, end)
            player.isLoopEnabled = true
        }
    }

    private func reanalyzeSongTiming() async {
        guard let url = song.audioFileURL, !isReanalyzing else { return }
        let wasPlaying = player.isPlaying
        player.stop()
        isReanalyzing = true
        defer { isReanalyzing = false }

        do {
            let result = try await analyzer.analyze(url: url, extendedChords: extendedChords)
            for oldChord in song.chords { modelContext.delete(oldChord) }
            for oldBeat in song.beats { modelContext.delete(oldBeat) }
            for oldNote in song.midiNotes { modelContext.delete(oldNote) }
            song.chords.removeAll()
            song.beats.removeAll()
            song.midiNotes.removeAll()

            song.duration = result.duration
            song.bpm = result.bpm
            song.timeSignatureNumerator = result.timeSignatureNumerator
            song.detectedKeyRoot = result.keyRoot
            song.detectedKeyIsMinor = result.keyIsMinor
            song.waveformSamples = result.waveformSamples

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

            try? modelContext.save()
            let rebuilt = buildQuantizedScore()
            cachedScore = rebuilt
            player.load(
                url: url,
                fallbackDuration: max(song.duration, rebuilt.totalDuration),
                beats: sortedBeats.map(\.timestamp),
                scoreNotes: rebuilt.playableNotes
            )
            if wasPlaying {
                player.play()
            }
        } catch {
            // Leave existing analysis untouched if re-analysis fails.
        }
    }

    private func runLyricsTranscription() async {
        guard let url = song.audioFileURL else { return }
        isTranscribingLyrics = true
        defer { isTranscribingLyrics = false }
        if let lines = try? await LyricsTranscriber.transcribeLyrics(from: url), !lines.isEmpty {
            song.lyrics.removeAll()
            for item in lines {
                song.lyrics.append(
                    LyricLine(
                        startTime: item.startTime,
                        endTime: item.endTime,
                        text: item.text,
                        languageCode: item.languageCode
                    )
                )
            }
            try? modelContext.save()
        }
    }
}
