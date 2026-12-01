//
//  ScoreLibraryView.swift
//  BigNote
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum ScoreLibraryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case beginner = "Beginner"
    case intermediate = "Intermediate"
    case advanced = "Advanced"

    var id: String { rawValue }
}

struct ScoreLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Song.createdAt, order: .reverse) private var existingSongs: [Song]
    @AppStorage("bignote.extendedChords") private var extendedChords = true

    var onOpenSongInScoreMode: (Song) -> Void

    @State private var activeFilter: ScoreLibraryFilter = .all
    @State private var searchText = ""
    @State private var showScoreFileImporter = false
    @State private var pendingMidiFile: ParsedMidiFile?
    @State private var alertMessage: String?

    private var filteredCatalog: [CuratedPianoScore] {
        PianoScoreLibrary.catalog.filter { item in
            let matchesTier: Bool = switch activeFilter {
            case .all: true
            case .beginner: item.difficulty == .beginner
            case .intermediate: item.difficulty == .intermediate
            case .advanced: item.difficulty == .advanced
            }
            guard matchesTier else { return false }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty { return true }
            return item.title.localizedCaseInsensitiveContains(q)
                || item.composer.localizedCaseInsensitiveContains(q)
                || item.era.localizedCaseInsensitiveContains(q)
                || item.keyDisplay.localizedCaseInsensitiveContains(q)
        }
    }

    private func columns(for width: CGFloat) -> [GridItem] {
        let count: Int
        if width > 960 { count = 4 }
        else if width > 620 { count = 3 }
        else { count = 2 }
        return Array(repeating: GridItem(.flexible(), spacing: 14), count: count)
    }

    private var importContentTypes: [UTType] {
        var types: [UTType] = [.midi, .xml]
        if let musicXML = UTType(filenameExtension: "musicxml") {
            types.append(musicXML)
        }
        return types
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ZStack {
                    BigNoteSceneBackground(accent: .bigNoteGold, secondaryAccent: .bigNoteCyan)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            // Top Hero Banner Card with Import MIDI / MusicXML action + Siri Circle-i.
                            HStack(spacing: 14) {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 6) {
                                        Label("Piano Ink Repertoire", systemImage: "music.pages.fill")
                                            .font(.headline.weight(.bold))
                                            .foregroundStyle(.white)
                                        InfoCircleButton(topic: .scoreLibrary)
                                    }
                                    Text("Open two-hand scores directly into Grand Staff, Falling Notes & Learn Mode—or import your own MIDI & MusicXML files.")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.72))
                                }

                                Spacer(minLength: 4)

                                Button {
                                    showScoreFileImporter = true
                                } label: {
                                    VStack(spacing: 5) {
                                        Image(systemName: "doc.badge.plus")
                                            .font(.title3.weight(.bold))
                                            .foregroundStyle(Color.bigNoteObsidian)
                                        Text("MIDI / XML")
                                            .font(.caption2.weight(.heavy))
                                            .foregroundStyle(Color.bigNoteObsidian)
                                    }
                                    .frame(width: 82, height: 68)
                                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.bigNoteGold))
                                }
                                .buttonStyle(.plain)
                            }
                            .glassCard(accent: .bigNoteGold, cornerRadius: 24, padding: 16)

                            // Difficulty Filter Capsules inside Liquid Glass Container.
                            ScrollView(.horizontal, showsIndicators: false) {
                                GlassEffectContainer(spacing: 8) {
                                    HStack(spacing: 8) {
                                        ForEach(ScoreLibraryFilter.allCases) { filter in
                                            let selected = filter == activeFilter
                                            Button {
                                                withAnimation(.snappy(duration: 0.22)) {
                                                    activeFilter = filter
                                                }
                                            } label: {
                                                Text(filter.rawValue)
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(selected ? Color.bigNoteObsidian : .white.opacity(0.88))
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 8)
                                                    .background {
                                                        if selected {
                                                            Capsule().fill(Color.bigNoteGold)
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

                            // Adaptive 2/3/4-Column Curated Score Cards.
                            if filteredCatalog.isEmpty {
                                ContentUnavailableView(
                                    "No Matching Scores",
                                    systemImage: "music.pages",
                                    description: Text("Try another difficulty filter or import a .mid or .musicxml file.")
                                )
                                .padding(.vertical, 32)
                            } else {
                                LazyVGrid(columns: columns(for: geo.size.width), spacing: 14) {
                                    ForEach(filteredCatalog) { scoreItem in
                                        Button {
                                            openCuratedScore(scoreItem)
                                        } label: {
                                            curatedScoreCard(scoreItem)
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
            .navigationTitle("Scores")
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .searchable(text: $searchText, prompt: "Search composers, pieces, or keys")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Import MIDI / XML", systemImage: "plus") {
                        showScoreFileImporter = true
                    }
                }
            }
            .fileImporter(
                isPresented: $showScoreFileImporter,
                allowedContentTypes: importContentTypes,
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        importSymbolicScore(from: url)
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
                    saveAndOpenMidiFile(wrapper.file, notes: combinedNotes)
                }
            }
            .alert("Score Import", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    // MARK: - Card UI

    private func curatedScoreCard(_ item: CuratedPianoScore) -> some View {
        let accent = BigNotePalette.accent(forPitchClass: item.colorSeed)
        let diffColor: Color = switch item.difficulty {
        case .beginner: .bigNoteMint
        case .intermediate: .bigNoteCyan
        case .advanced: .bigNoteCoral
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(item.difficulty.rawValue.uppercased())
                    .font(.system(size: 9.5, weight: .heavy))
                    .foregroundStyle(Color.bigNoteObsidian)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(diffColor))

                Spacer()

                Text(item.era)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Text(item.composer)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                    .lineLimit(1)
            }

            Text(item.subtitle)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.65))
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 2)

            HStack(spacing: 6) {
                badgePill(item.keyDisplay, tint: .bigNoteGold)
                badgePill(item.timeSignatureDisplay, tint: .bigNoteCyan)
                Spacer(minLength: 0)
                Text("\(Int(item.bpm))")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 172, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(BigNotePalette.songCardGradient(seed: item.colorSeed))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(accent.opacity(0.28), lineWidth: 1)
                }
        }
        .shadow(color: .black.opacity(0.28), radius: 12, y: 6)
    }

    private func badgePill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(0.16)))
    }

    // MARK: - Actions

    private func openCuratedScore(_ item: CuratedPianoScore) {
        // Reuse existing saved copy in SwiftData so user's edits/loops/transposition persist!
        if let existing = existingSongs.first(where: { $0.sourceType == .scoreLibrary && $0.sourceURLString == item.id }) {
            onOpenSongInScoreMode(existing)
            return
        }

        let analyzed = SymbolicScoreAnalyzer.analyze(
            notes: item.notes,
            bpm: item.bpm,
            timeSignatureNumerator: item.timeSignatureNumerator,
            timeSignatureDenominator: item.timeSignatureDenominator,
            duration: item.duration,
            extendedChords: extendedChords
        )

        let song = Song(
            title: item.title,
            artist: item.composer,
            duration: item.duration,
            bpm: item.bpm,
            timeSignatureNumerator: item.timeSignatureNumerator,
            timeSignatureDenominator: item.timeSignatureDenominator,
            detectedKeyRoot: item.keyRoot,
            detectedKeyIsMinor: item.keyIsMinor,
            sourceType: .scoreLibrary,
            sourceURLString: item.id,
            waveformSamples: analyzed.waveform,
            colorSeed: item.colorSeed
        )

        for c in analyzed.chords {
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
        for b in analyzed.beats {
            song.beats.append(
                BeatMarker(timestamp: b.timestamp, barIndex: b.barIndex, beatInBar: b.beatInBar, isDownbeat: b.isDownbeat)
            )
        }
        for n in item.notes {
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
        onOpenSongInScoreMode(song)
    }

    private func importSymbolicScore(from url: URL) {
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
                    saveAndOpenMidiFile(parsed, notes: parsed.tracks.flatMap(\.notes))
                }
            } else {
                let parsed = try MusicXMLParser.parse(data: data, fallbackTitle: fallbackTitle)
                saveAndOpenMusicXML(parsed)
            }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func saveAndOpenMidiFile(_ parsed: ParsedMidiFile, notes: [ExtractedMidiNote]) {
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
        onOpenSongInScoreMode(song)
    }

    private func saveAndOpenMusicXML(_ parsed: ParsedMusicXMLScore) {
        let analyzed = SymbolicScoreAnalyzer.analyze(
            notes: parsed.notes,
            bpm: parsed.bpm,
            timeSignatureNumerator: parsed.timeSignatureNumerator,
            timeSignatureDenominator: parsed.timeSignatureDenominator,
            duration: parsed.duration,
            extendedChords: extendedChords
        )
        let finalChords = parsed.chords.isEmpty ? analyzed.chords : parsed.chords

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

        for c in finalChords {
            song.chords.append(ChordEvent(startTime: c.startTime, endTime: c.endTime, barIndex: c.barIndex, beatInBar: c.beatInBar, symbol: c.symbol, confidence: c.confidence))
        }
        for b in analyzed.beats {
            song.beats.append(BeatMarker(timestamp: b.timestamp, barIndex: b.barIndex, beatInBar: b.beatInBar, isDownbeat: b.isDownbeat))
        }
        for n in parsed.notes {
            song.midiNotes.append(MidiNoteEvent(midiPitch: n.midiPitch, startTime: n.startTime, duration: n.duration, velocity: n.velocity, handRaw: n.handRaw))
        }

        modelContext.insert(song)
        try? modelContext.save()
        onOpenSongInScoreMode(song)
    }
}

struct IdentifiableMidiFile: Identifiable {
    let id = UUID()
    let file: ParsedMidiFile
}
