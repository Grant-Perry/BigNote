//
//  ExportSheetView.swift
//  BigNote
//

import SwiftUI

struct ExportSheetView: View {
    let song: Song
    let quantizedScore: QuantizedPianoScore
    let playbackRate: Float
    let pitchSemitones: Int
    let stemMixer: StemMixerState

    @AppStorage(NoteNamingStyle.storageKey) private var namingStyleRaw = NoteNamingStyle.letters.rawValue
    @AppStorage("bignote.scoreShowChords") private var showChords = true
    @AppStorage("bignote.scoreShowRoman") private var showRomanNumerals = false
    @AppStorage("bignote.scoreMeasuresPerLine") private var measuresPerLine = 4

    @Environment(\.dismiss) private var dismiss
    @State private var exportedPianoScorePDFURL: URL?
    @State private var exportedMusicXMLURL: URL?
    @State private var exportedChordPDFURL: URL?
    @State private var exportedMIDIURL: URL?
    @State private var exportedWAVURL: URL?
    @State private var isRenderingWAV = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    exportTile(
                        title: "PDF Piano Score (Grand Staff)",
                        subtitle: "Printable two-hand sheet music • \(quantizedScore.measureCount) bars • \(quantizedScore.keySpec.displayName) • \(quantizedScore.timeSignatureDisplay)",
                        icon: "music.pages.fill",
                        accent: .bigNoteCyan,
                        readyURL: exportedPianoScorePDFURL
                    ) {
                        generatePianoScorePDF()
                    }

                    exportTile(
                        title: "MusicXML Score (.musicxml)",
                        subtitle: "Two-staff notation for MuseScore, Sibelius, Dorico, Finale & Piano Ink",
                        icon: "doc.text.fill",
                        accent: .bigNoteGold,
                        readyURL: exportedMusicXMLURL
                    ) {
                        generateMusicXML()
                    }

                    exportTile(
                        title: "Standard MIDI (.mid)",
                        subtitle: "\(quantizedScore.playableNotes.count) transposed notes ready for Logic, GarageBand & Ableton",
                        icon: "pianokeys",
                        accent: .bigNoteMint,
                        readyURL: exportedMIDIURL
                    ) {
                        generateMIDI()
                    }

                    exportTile(
                        title: "PDF Chord Sheet",
                        subtitle: "Printable bar grid, key, BPM, capo & synced lyrics",
                        icon: "doc.richtext.fill",
                        accent: .bigNoteAmber,
                        readyURL: exportedChordPDFURL
                    ) {
                        generateChordPDF()
                    }

                    if song.audioFileURL != nil {
                        exportTile(
                            title: "Audio / Stem Mix (.wav)",
                            subtitle: "Offline render with current speed (\(Int(playbackRate * 100))%), pitch (\(pitchSemitones) st) & stem levels",
                            icon: "waveform.circle.fill",
                            accent: .bigNoteViolet,
                            readyURL: exportedWAVURL,
                            isLoading: isRenderingWAV
                        ) {
                            Task { await generateWAV() }
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.bigNoteCoral)
                            .padding()
                            .shadedGlass(cornerRadius: 14, accent: .bigNoteCoral)
                    }
                }
                .padding(18)
            }
            .navigationTitle("Export Studio Pack")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                generatePianoScorePDF()
                generateMusicXML()
                generateChordPDF()
                if !quantizedScore.playableNotes.isEmpty {
                    generateMIDI()
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func exportTile(
        title: String,
        subtitle: String,
        icon: String,
        accent: Color,
        readyURL: URL?,
        isLoading: Bool = false,
        onPrepare: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(accent)
                    .frame(width: 44, height: 44)
                    .shadedGlass(cornerRadius: 14, accent: accent)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
            }

            if let readyURL {
                ShareLink(item: readyURL) {
                    Label("Share \(title)", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .foregroundStyle(Color.bigNoteObsidian)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent))
                }
            } else {
                Button(action: onPrepare) {
                    HStack {
                        if isLoading {
                            ProgressView().tint(Color.bigNoteObsidian)
                        }
                        Text(isLoading ? "Rendering Audio…" : "Generate \(title)")
                            .font(.subheadline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .foregroundStyle(Color.bigNoteObsidian)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent))
                }
                .buttonStyle(.plain)
                .disabled(isLoading)
            }
        }
        .glassCard(accent: accent, cornerRadius: 22, padding: 16)
    }

    private func makeSnapshot() -> ExportSongSnapshot {
        let chords = song.sortedChords.map { ev -> (Int, String) in
            let sym = ev.symbol.transposed(by: song.transposeSemitones).shapeForCapo(song.preferredCapo)
            return (ev.barIndex, sym.displayName())
        }
        let lyrics = song.sortedLyrics.map { line -> (String, String) in
            let s = max(0, Int(line.startTime))
            return (String(format: "%d:%02d", s / 60, s % 60), line.text)
        }
        let midi = quantizedScore.playableNotes.map {
            ExtractedMidiNote(
                midiPitch: $0.midiPitch,
                startTime: $0.startTime,
                duration: $0.duration,
                velocity: $0.velocity,
                handRaw: $0.hand.rawValue
            )
        }
        return ExportSongSnapshot(
            title: song.title,
            artist: song.artist,
            keyDisplay: song.keyDisplayString,
            bpm: song.bpm,
            capo: song.preferredCapo,
            transpose: song.transposeSemitones,
            chords: chords,
            lyrics: lyrics,
            midiNotes: midi,
            audioURL: song.audioFileURL
        )
    }

    private func generatePianoScorePDF() {
        do {
            let style = NoteNamingStyle(rawValue: namingStyleRaw) ?? .letters
            exportedPianoScorePDFURL = try ExportService.exportPianoScorePDF(
                for: quantizedScore,
                measuresPerLine: measuresPerLine,
                showChords: showChords,
                showRomanNumerals: showRomanNumerals,
                namingStyle: style
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func generateMusicXML() {
        do {
            exportedMusicXMLURL = try ExportService.exportMusicXML(for: quantizedScore)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func generateChordPDF() {
        do {
            exportedChordPDFURL = try ExportService.exportPDF(for: makeSnapshot())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func generateMIDI() {
        do {
            exportedMIDIURL = try ExportService.exportMIDI(for: makeSnapshot())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func generateWAV() async {
        guard let url = song.audioFileURL else {
            errorMessage = "No local audio file attached to this song."
            return
        }
        isRenderingWAV = true
        defer { isRenderingWAV = false }
        do {
            let title = song.title
            let rate = playbackRate
            let pitch = pitchSemitones
            let mix = stemMixer
            let outURL = try await Task.detached(priority: .userInitiated) {
                try ExportService.exportWAV(
                    sourceURL: url,
                    title: title,
                    rate: rate,
                    pitchSemitones: pitch,
                    stemMixer: mix
                )
            }.value
            exportedWAVURL = outURL
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
