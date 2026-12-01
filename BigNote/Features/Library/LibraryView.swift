//
//  LibraryView.swift
//  BigNote
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case favorites = "Favorites"
    case scores = "Scores"
    case files = "Files"
    case live = "Live"
    case online = "Online"

    var id: String { rawValue }
}

struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Song.createdAt, order: .reverse) private var songs: [Song]
    @AppStorage("bignote.extendedChords") private var extendedChords = true
    @AppStorage("bignote.seededDemos") private var seededDemos = false

    @Binding var selectedSong: Song?
    @Binding var preferredInitialDeckTab: StudioDeckTab
    var onSwitchTab: (BigNoteTab) -> Void

    @State private var searchText = ""
    @State private var activeFilter: LibraryFilter = .all
    @State private var showFileImporter = false
    @State private var showAppleMusicPicker = false
    @State private var pendingMidiFile: ParsedMidiFile?
    @State private var isAnalyzing = false
    @State private var analysisProgress: Double = 0
    @State private var analysisStage = ""
    @State private var alertMessage: String?

    private let analyzer = AudioFileAnalyzer()

    private var importContentTypes: [UTType] {
        var types: [UTType] = [.audio, .movie, .midi, .xml]
        if let musicXML = UTType(filenameExtension: "musicxml") {
            types.append(musicXML)
        }
        return types
    }

    private func cardColumns(for width: CGFloat) -> [GridItem] {
        let count: Int
        if width > 960 { count = 4 }
        else if width > 620 { count = 3 }
        else { count = 2 }
        return Array(repeating: GridItem(.flexible(), spacing: 14), count: count)
    }

    private var filteredSongs: [Song] {
        songs.filter { song in
            let matchesFilter: Bool = switch activeFilter {
            case .all: true
            case .favorites: song.isFavorite
            case .scores: song.sourceType == .midiFile || song.sourceType == .musicXML || song.sourceType == .scoreLibrary
            case .files: song.sourceType == .localFile || song.sourceType == .appleMusic || song.sourceType == .studioDemo
            case .live: song.sourceType == .liveMic
            case .online: song.sourceType == .youtube || song.sourceType == .soundCloud || song.sourceType == .spotifyMatch
            }
            guard matchesFilter else { return false }
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if query.isEmpty { return true }
            return song.title.localizedCaseInsensitiveContains(query)
                || song.artist.localizedCaseInsensitiveContains(query)
                || song.keyDisplayString.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let isLandscape = geo.size.width > geo.size.height
                ZStack {
                    BigNoteSceneBackground(accent: .bigNoteCyan, secondaryAccent: .bigNoteViolet)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            // Quick Studio Capture Cluster.
                            QuickActionsCluster(
                                isLandscape: isLandscape,
                                onImportFiles: { showFileImporter = true },
                                onOpenLiveMic: { onSwitchTab(.liveMic) },
                                onOpenBrowse: { onSwitchTab(.browse) },
                                onOpenAppleMusic: { showAppleMusicPicker = true }
                            )

                            // Active File Analysis Progress Card.
                            if isAnalyzing {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        ProgressView()
                                            .tint(.bigNoteGold)
                                        Text(analysisStage)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(.white)
                                        Spacer()
                                        Text("\(Int((analysisProgress * 100).rounded()))%")
                                            .font(.caption.monospacedDigit().weight(.heavy))
                                            .foregroundStyle(Color.bigNoteGold)
                                    }
                                    ProgressView(value: analysisProgress)
                                        .tint(.bigNoteGold)
                                }
                                .glassCard(accent: .bigNoteGold, cornerRadius: 20, padding: 16)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            }

                            // Filter Chips inside Liquid Glass Container.
                            ScrollView(.horizontal, showsIndicators: false) {
                                GlassEffectContainer(spacing: 8) {
                                    HStack(spacing: 8) {
                                        ForEach(LibraryFilter.allCases) { filter in
                                            let isSelected = filter == activeFilter
                                            Button {
                                                withAnimation(.snappy(duration: 0.22)) {
                                                    activeFilter = filter
                                                }
                                            } label: {
                                                Text(filter.rawValue)
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(isSelected ? Color.bigNoteObsidian : .white.opacity(0.88))
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 8)
                                                    .background {
                                                        if isSelected {
                                                            Capsule().fill(Color.bigNoteCyan)
                                                        }
                                                    }
                                                    .liquidGlassChrome(in: Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .padding(.vertical, 2)
                            }

                            // Adaptive 2/3/4-Column Song Cards Grid.
                            if filteredSongs.isEmpty {
                                ContentUnavailableView(
                                    "No Tracks Found",
                                    systemImage: "music.note.list",
                                    description: Text("Import any MP3, WAV, M4A, or video file—or open Live Mic to jam.")
                                )
                                .padding(.vertical, 36)
                            } else {
                                LazyVGrid(columns: cardColumns(for: geo.size.width), spacing: 14) {
                                    ForEach(filteredSongs, id: \.id) { song in
                                        Button {
                                            let isScore = song.sourceType == .midiFile || song.sourceType == .musicXML || song.sourceType == .scoreLibrary
                                            preferredInitialDeckTab = isScore ? .score : .stage
                                            selectedSong = song
                                        } label: {
                                            SongCardView(
                                                song: song,
                                                onToggleFavorite: {
                                                    song.isFavorite.toggle()
                                                    try? modelContext.save()
                                                },
                                                onDelete: {
                                                    deleteSong(song)
                                                }
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 32)
                    }
                }
            }
            .navigationTitle("BigNote")
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .searchable(text: $searchText, prompt: "Search songs, artists, or keys")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Import Audio", systemImage: "plus") {
                        showFileImporter = true
                    }
                }
            }
            .navigationDestination(item: $selectedSong) { song in
                SongPlayerView(song: song, initialTab: preferredInitialDeckTab)
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: importContentTypes,
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let first = urls.first {
                        handleImportedFile(url: first)
                    }
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
            .sheet(item: Binding(
                get: { pendingMidiFile.map { IdentifiableMidiFile(file: $0) } },
                set: { if $0 == nil { pendingMidiFile = nil } }
            )) { wrapper in
                MidiTrackPickerSheet(parsedFile: wrapper.file) { combinedNotes in
                    pendingMidiFile = nil
                    saveAndOpenMidiScore(wrapper.file, notes: combinedNotes)
                }
            }
            .sheet(isPresented: $showAppleMusicPicker) {
                AppleMusicPickerView(
                    onSelectTrack: { url, title, artist in
                        Task {
                            await importLocalMedia(
                                from: url,
                                sourceType: .appleMusic,
                                overrideTitle: title,
                                overrideArtist: artist
                            )
                        }
                    },
                    onUnavailableDRM: { message in
                        alertMessage = message
                    }
                )
            }
            .alert("BigNote", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
            .task {
                await seedStudioDemosIfNeeded()
            }
        }
    }

    // MARK: - Media & Symbolic Score Import

    private func handleImportedFile(url: URL) {
        let ext = url.pathExtension.lowercased()
        if ext == "mid" || ext == "midi" || ext == "musicxml" || ext == "xml" {
            importSymbolicFile(from: url)
        } else {
            Task { await importLocalMedia(from: url, sourceType: .localFile) }
        }
    }

    private func importSymbolicFile(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let data = try Data(contentsOf: url)
            let ext = url.pathExtension.lowercased()
            let fallbackTitle = url.deletingPathExtension().lastPathComponent

            if ext == "mid" || ext == "midi" {
                let parsed = try MidiFileParser.parse(data: data, fallbackTitle: fallbackTitle)
                if parsed.tracks.count > 1 {
                    pendingMidiFile = parsed
                } else {
                    saveAndOpenMidiScore(parsed, notes: parsed.tracks.flatMap(\.notes))
                }
            } else {
                let parsed = try MusicXMLParser.parse(data: data, fallbackTitle: fallbackTitle)
                let analyzed = SymbolicScoreAnalyzer.analyze(
                    notes: parsed.notes,
                    bpm: parsed.bpm,
                    timeSignatureNumerator: parsed.timeSignatureNumerator,
                    timeSignatureDenominator: parsed.timeSignatureDenominator,
                    duration: parsed.duration,
                    extendedChords: extendedChords
                )
                let chordsToSave = parsed.chords.isEmpty ? analyzed.chords : parsed.chords

                let song = Song(
                    title: parsed.title,
                    artist: parsed.artist,
                    duration: parsed.duration,
                    bpm: parsed.bpm,
                    timeSignatureNumerator: parsed.timeSignatureNumerator,
                    timeSignatureDenominator: parsed.timeSignatureDenominator,
                    detectedKeyRoot: parsed.keyRoot,
                    detectedKeyIsMinor: parsed.keyIsMinor,
                    sourceType: .musicXML,
                    waveformSamples: analyzed.waveform,
                    colorSeed: parsed.keyRoot.rawValue
                )
                for c in chordsToSave {
                    song.chords.append(ChordEvent(startTime: c.startTime, endTime: c.endTime, barIndex: c.barIndex, beatInBar: c.beatInBar, symbol: c.symbol, confidence: c.confidence))
                }
                for b in analyzed.beats {
                    song.beats.append(BeatMarker(timestamp: b.timestamp, barIndex: b.barIndex, beatInBar: b.beatInBar, isDownbeat: b.isDownbeat))
                }
                for n in parsed.notes {
                    song.midiNotes.append(MidiNoteEvent(midiPitch: n.midiPitch, startTime: n.startTime, duration: n.duration, velocity: n.velocity, handRaw: n.handRaw))
                }
                modelContext.insert(song)
                try modelContext.save()
                preferredInitialDeckTab = .score
                selectedSong = song
            }
        } catch {
            alertMessage = "Could not import score: \(error.localizedDescription)"
        }
    }

    private func saveAndOpenMidiScore(_ parsed: ParsedMidiFile, notes: [ExtractedMidiNote]) {
        let analyzed = SymbolicScoreAnalyzer.analyze(
            notes: notes,
            bpm: parsed.bpm,
            timeSignatureNumerator: parsed.timeSignatureNumerator,
            timeSignatureDenominator: parsed.timeSignatureDenominator,
            duration: parsed.duration,
            extendedChords: extendedChords
        )

        let song = Song(
            title: parsed.title,
            artist: "MIDI Import",
            duration: parsed.duration,
            bpm: parsed.bpm,
            timeSignatureNumerator: parsed.timeSignatureNumerator,
            timeSignatureDenominator: parsed.timeSignatureDenominator,
            detectedKeyRoot: parsed.keyRoot,
            detectedKeyIsMinor: parsed.keyIsMinor,
            sourceType: .midiFile,
            waveformSamples: analyzed.waveform,
            colorSeed: parsed.keyRoot.rawValue
        )
        for c in analyzed.chords {
            song.chords.append(ChordEvent(startTime: c.startTime, endTime: c.endTime, barIndex: c.barIndex, beatInBar: c.beatInBar, symbol: c.symbol, confidence: c.confidence))
        }
        for b in analyzed.beats {
            song.beats.append(BeatMarker(timestamp: b.timestamp, barIndex: b.barIndex, beatInBar: b.beatInBar, isDownbeat: b.isDownbeat))
        }
        for n in notes {
            song.midiNotes.append(MidiNoteEvent(midiPitch: n.midiPitch, startTime: n.startTime, duration: n.duration, velocity: n.velocity, handRaw: n.handRaw))
        }

        modelContext.insert(song)
        try? modelContext.save()
        preferredInitialDeckTab = .score
        selectedSong = song
    }

    private func importLocalMedia(
        from sourceURL: URL,
        sourceType: SongSourceType,
        overrideTitle: String? = nil,
        overrideArtist: String? = nil
    ) async {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        withAnimation(.snappy) {
            isAnalyzing = true
            analysisProgress = 0.04
            analysisStage = "Copying media to BigNote Studio…"
        }
        defer {
            withAnimation(.snappy) { isAnalyzing = false }
        }

        do {
            let ext = sourceURL.pathExtension.isEmpty ? "m4a" : sourceURL.pathExtension
            let storedFileName = "\(UUID().uuidString).\(ext)"
            let destination = SongAudioStorage.fileURL(for: storedFileName)

            if sourceType == .localFile {
                try FileManager.default.copyItem(at: sourceURL, to: destination)
            }

            let analysisURL = sourceType == .localFile ? destination : sourceURL
            let result = try await analyzer.analyze(
                url: analysisURL,
                extendedChords: extendedChords
            ) { progress, stage in
                Task { @MainActor in
                    self.analysisProgress = progress
                    self.analysisStage = stage
                }
            }

            let cleanTitle = overrideTitle ?? sourceURL.deletingPathExtension().lastPathComponent
            let cleanArtist = overrideArtist ?? (sourceType == .localFile ? "Local Recording" : "Apple Music")

            let song = Song(
                title: cleanTitle,
                artist: cleanArtist,
                duration: result.duration,
                bpm: result.bpm,
                timeSignatureNumerator: result.timeSignatureNumerator,
                detectedKeyRoot: result.keyRoot,
                detectedKeyIsMinor: result.keyIsMinor,
                sourceType: sourceType,
                audioFileName: sourceType == .localFile ? storedFileName : nil,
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
                        velocity: n.velocity
                    )
                )
            }

            modelContext.insert(song)
            try modelContext.save()
            selectedSong = song
        } catch {
            alertMessage = "Could not analyze file: \(error.localizedDescription)"
        }
    }

    private func deleteSong(_ song: Song) {
        if let url = song.audioFileURL {
            try? FileManager.default.removeItem(at: url)
        }
        modelContext.delete(song)
        try? modelContext.save()
    }

    /// Generates 3 real, playable synthesized studio tracks on first launch so every feature works immediately.
    private func seedStudioDemosIfNeeded() async {
        guard !seededDemos, songs.isEmpty else { return }
        seededDemos = true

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
                    // Populate MIDI notes from the progression so Midify Piano Roll & .mid export shine immediately.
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
