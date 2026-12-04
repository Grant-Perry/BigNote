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
    @AppStorage(DemoTrackManager.showDemosKey) private var showStudioDemos = false
    @AppStorage(DemoTrackManager.seededDemosKey) private var seededDemos = false
    @AppStorage("bignote.library.recordingsExpanded") private var isRecordingsExpanded = true

    @Binding var selectedSong: Song?
    @Binding var preferredInitialDeckTab: StudioDeckTab
    var onSwitchTab: (BigNoteTab) -> Void

    @State private var searchText = ""
    @State private var activeFilter: LibraryFilter = .all
    @State private var isManagingRecordings = false
    @State private var selectedSongIDs: Set<UUID> = []
    @State private var showBatchDeleteConfirm = false
    @State private var removedDemoNoticeVisible = false
    @State private var showFileImporter = false
    @State private var showAppleMusicPicker = false
    @State private var pendingMidiFile: ParsedMidiFile?
    @State private var isAnalyzing = false
    @State private var analysisProgress: Double = 0
    @State private var analysisStage = ""
    @State private var alertMessage: String?
    @State private var songPendingRename: Song?
    @State private var renameDraftTitle = ""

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
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    }

    /// Respects the sticky Studio Demos setting — studio demos stay hidden unless enabled in Studio Settings.
    private var visibleSongs: [Song] {
        songs.filter { showStudioDemos || $0.sourceType != .studioDemo }
    }

    private var filteredSongs: [Song] {
        visibleSongs.filter { song in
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

    private var isSearchActive: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var effectiveRecordingsExpanded: Bool {
        isRecordingsExpanded || isSearchActive
    }

    private var allFilteredSelected: Bool {
        !filteredSongs.isEmpty && filteredSongs.allSatisfy { selectedSongIDs.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let isLandscape = geo.size.width > geo.size.height
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Clear Getting-Started Action Card.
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

                        // Collapsible & Manageable Recordings Card.
                        recordingsCard(availableWidth: geo.size.width)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
            }
            // Background rather than a ZStack sibling so the full-bleed scene
            // does not inflate past the safe area and strip bottom footer insets.
            .background {
                BigNoteSceneBackground(accent: .bigNoteCyan, secondaryAccent: .bigNoteViolet)
            }
            .bigNoteAppFooter()
            .navigationTitle("BigNote")
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .searchable(text: $searchText, prompt: "Search recordings, artists, or keys")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Live Mic", systemImage: "waveform.and.mic") {
                            onSwitchTab(.liveMic)
                        }
                        Button("Import File", systemImage: "folder.badge.plus") {
                            showFileImporter = true
                        }
                        Button("YouTube & Web", systemImage: "play.rectangle.fill") {
                            onSwitchTab(.browse)
                        }
                        Button("Apple Music", systemImage: "music.note") {
                            showAppleMusicPicker = true
                        }
                    } label: {
                        Label("Add Song", systemImage: "plus")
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
            .confirmationDialog(
                "Remove \(selectedSongIDs.count) \(selectedSongIDs.count == 1 ? "Recording" : "Recordings")?",
                isPresented: $showBatchDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Remove Selected", role: .destructive) {
                    deleteSelectedSongs()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Removed recordings and their local audio files are deleted from this device. Default demos can be restored anytime in Studio Settings.")
            }
            .alert("BigNote", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
            .onChange(of: visibleSongs.count) { _, newCount in
                if newCount == 0 {
                    isManagingRecordings = false
                    selectedSongIDs.removeAll()
                } else {
                    let validIDs = Set(visibleSongs.map(\.id))
                    selectedSongIDs.formIntersection(validIDs)
                }
            }
            .task {
                if showStudioDemos && !seededDemos {
                    await DemoTrackManager.seedDemosIfEmpty(in: modelContext, existingSongs: songs)
                }
            }
        }
        .alert("Rename Recording", isPresented: Binding(
            get: { songPendingRename != nil },
            set: { if !$0 { songPendingRename = nil } }
        )) {
            TextField("Recording name", text: $renameDraftTitle)
                .textInputAutocapitalization(.words)
            Button("Cancel", role: .cancel) {
                songPendingRename = nil
            }
            Button("Save") {
                commitRename()
            }
            .disabled(renameDraftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text("Enter a new name for this recording.")
        }
    }

    // MARK: - Collapsible Recordings Card

    private func recordingsCard(availableWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Card Header: Collapse/Expand + Count + Manage Toggle.
            HStack(spacing: 10) {
                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        isRecordingsExpanded.toggle()
                        if !isRecordingsExpanded {
                            isManagingRecordings = false
                            selectedSongIDs.removeAll()
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(Color.bigNoteCyan)
                            .rotationEffect(.degrees(effectiveRecordingsExpanded ? 0 : -90))
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.bigNoteCyan.opacity(0.14)))

                        Text("Recordings")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)

                        Text("\(visibleSongs.count)")
                            .font(.caption2.monospacedDigit().weight(.heavy))
                            .foregroundStyle(Color.bigNoteGold)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .shadedGlass(cornerRadius: 8, accent: .bigNoteGold)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(effectiveRecordingsExpanded ? "Collapse Recordings" : "Expand Recordings")
                .accessibilityValue("\(visibleSongs.count) recordings")

                Spacer(minLength: 8)

                if !visibleSongs.isEmpty {
                    if effectiveRecordingsExpanded {
                        Button {
                            withAnimation(.snappy(duration: 0.22)) {
                                isManagingRecordings.toggle()
                                if !isManagingRecordings {
                                    selectedSongIDs.removeAll()
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: isManagingRecordings ? "checkmark" : "trash")
                                    .font(.caption2.weight(.bold))
                                Text(isManagingRecordings ? "Done" : "Manage")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(isManagingRecordings ? Color.bigNoteObsidian : .white.opacity(0.9))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background {
                                if isManagingRecordings {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.bigNoteCyan)
                                }
                            }
                            .shadedGlass(
                                cornerRadius: 10,
                                isFocused: isManagingRecordings,
                                accent: isManagingRecordings ? .bigNoteCyan : .bigNoteCoral
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            withAnimation(.snappy(duration: 0.25)) {
                                isRecordingsExpanded = true
                            }
                        } label: {
                            Text("Show")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color.bigNoteCyan)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .shadedGlass(cornerRadius: 10, accent: .bigNoteCyan)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !effectiveRecordingsExpanded {
                // Balanced collapsed summary so the card stays informative and never reads as a skinny strip.
                Text(collapsedSummaryText)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.snappy(duration: 0.25)) {
                            isRecordingsExpanded = true
                        }
                    }
            } else {
                // Subtle feedback banner after removing a canned demo track.
                if removedDemoNoticeVisible {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.bigNoteGold)
                        Text("Demo removed. Restore defaults anytime in Studio.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.85))
                        Spacer(minLength: 4)
                        Button("Studio") {
                            removedDemoNoticeVisible = false
                            onSwitchTab(.studio)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.bigNoteGold)
                        Button {
                            withAnimation(.snappy) { removedDemoNoticeVisible = false }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dismiss notice")
                    }
                    .padding(10)
                    .shadedGlass(cornerRadius: 12, accent: .bigNoteGold)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // Batch-management bar while Manage mode is active.
                if isManagingRecordings && !filteredSongs.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Button {
                                withAnimation(.snappy(duration: 0.18)) {
                                    if allFilteredSelected {
                                        for song in filteredSongs {
                                            selectedSongIDs.remove(song.id)
                                        }
                                    } else {
                                        for song in filteredSongs {
                                            selectedSongIDs.insert(song.id)
                                        }
                                    }
                                }
                            } label: {
                                Text(allFilteredSelected ? "Clear Selection" : "Select All")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white.opacity(0.9))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .shadedGlass(cornerRadius: 10, accent: .bigNoteCyan)
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            Button {
                                showBatchDeleteConfirm = true
                            } label: {
                                Label(
                                    selectedSongIDs.isEmpty ? "Remove" : "Remove (\(selectedSongIDs.count))",
                                    systemImage: "trash.fill"
                                )
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(selectedSongIDs.isEmpty ? Color.bigNoteCoral.opacity(0.28) : Color.bigNoteCoral)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(selectedSongIDs.isEmpty)
                        }

                        Text("Tap cards to select multiple, or tap the red trash button on any card to remove it immediately.")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.58))
                    }
                    .padding(10)
                    .shadedGlass(cornerRadius: 14, accent: .bigNoteCoral)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // Filter Chips inside Liquid Glass Container (shown only when recordings exist).
                if !visibleSongs.isEmpty {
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
                                            .padding(.horizontal, 13)
                                            .padding(.vertical, 7)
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
                }

                // Song Cards Grid or Clear Guided Empty State.
                if visibleSongs.isEmpty {
                    emptyLibraryState
                } else if filteredSongs.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.45))
                        Text("No matching recordings")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                        if activeFilter != .all {
                            Button("Show All Recordings") {
                                withAnimation(.snappy) { activeFilter = .all }
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.bigNoteCyan)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .shadedGlass(cornerRadius: 10, accent: .bigNoteCyan)
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    LazyVGrid(columns: cardColumns(for: availableWidth), spacing: 12) {
                        ForEach(filteredSongs, id: \.id) { song in
                            SongCardView(
                                song: song,
                                isManaging: isManagingRecordings,
                                isSelected: selectedSongIDs.contains(song.id),
                                onOpen: {
                                    let isScore = song.sourceType == .midiFile || song.sourceType == .musicXML || song.sourceType == .scoreLibrary
                                    preferredInitialDeckTab = isScore ? .score : .stage
                                    selectedSong = song
                                },
                                onToggleSelect: {
                                    withAnimation(.snappy(duration: 0.16)) {
                                        if selectedSongIDs.contains(song.id) {
                                            selectedSongIDs.remove(song.id)
                                        } else {
                                            selectedSongIDs.insert(song.id)
                                        }
                                    }
                                },
                                onToggleFavorite: {
                                    song.isFavorite.toggle()
                                    try? modelContext.save()
                                },
                                onRename: {
                                    renameDraftTitle = song.title
                                    songPendingRename = song
                                },
                                onDelete: {
                                    withAnimation(.snappy(duration: 0.22)) {
                                        deleteSong(song)
                                    }
                                }
                            )
                        }
                    }
                }
            }
        }
        .glassCard(accent: .bigNoteViolet, cornerRadius: 24, padding: 14)
    }

    private var collapsedSummaryText: String {
        if visibleSongs.isEmpty {
            return "No recordings yet — pick any source in Start a Song above."
        }
        let demoCount = visibleSongs.filter { $0.sourceType == .studioDemo }.count
        let noun = visibleSongs.count == 1 ? "recording" : "recordings"
        if demoCount > 0 {
            return "\(visibleSongs.count) \(noun) (\(demoCount) demo) hidden — tap to expand."
        }
        return "\(visibleSongs.count) \(noun) hidden — tap to expand."
    }

    private var emptyLibraryState: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.bigNoteViolet.opacity(0.2))
                    .frame(width: 52, height: 52)
                Image(systemName: "music.note.list")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.bigNoteCyan)
            }

            VStack(spacing: 4) {
                Text("No Recordings Yet")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)

                Text("Pick any source in Start a Song above to analyze a track. Your saved sessions appear here.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.66))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !showStudioDemos {
                Button {
                    onSwitchTab(.studio)
                } label: {
                    Label("Want sample songs? Turn on Demos in Studio", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.bigNoteGold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .shadedGlass(cornerRadius: 12, accent: .bigNoteGold)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 8)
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

    // MARK: - Rename & Deletion

    private func commitRename() {
        guard let song = songPendingRename else { return }
        let trimmed = renameDraftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        songPendingRename = nil
        guard !trimmed.isEmpty, trimmed != song.title else { return }
        song.title = trimmed
        try? modelContext.save()
    }

    private func deleteSong(_ song: Song) {
        let wasDemo = song.sourceType == .studioDemo
        if selectedSong?.id == song.id {
            selectedSong = nil
        }
        if songPendingRename?.id == song.id {
            songPendingRename = nil
        }
        selectedSongIDs.remove(song.id)
        DemoTrackManager.deleteSong(song, in: modelContext)
        if wasDemo {
            removedDemoNoticeVisible = true
        }
    }

    private func deleteSelectedSongs() {
        let targets = visibleSongs.filter { selectedSongIDs.contains($0.id) }
        guard !targets.isEmpty else { return }

        let removedAnyDemo = targets.contains { $0.sourceType == .studioDemo }
        if let current = selectedSong, targets.contains(where: { $0.id == current.id }) {
            selectedSong = nil
        }
        if let renaming = songPendingRename, targets.contains(where: { $0.id == renaming.id }) {
            songPendingRename = nil
        }
        selectedSongIDs.removeAll()
        DemoTrackManager.deleteSongs(targets, in: modelContext)
        if removedAnyDemo {
            removedDemoNoticeVisible = true
        }
        if visibleSongs.isEmpty {
            isManagingRecordings = false
        }
    }
}
