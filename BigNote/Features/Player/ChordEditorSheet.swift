//
//  ChordEditorSheet.swift
//  BigNote
//

import SwiftUI

struct ChordEditorSheet: View {
    let event: ChordEvent
    var onSave: (ChordSymbol) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedRoot: PitchClass
    @State private var selectedQuality: ChordQuality
    @State private var selectedBass: PitchClass?

    init(event: ChordEvent, onSave: @escaping (ChordSymbol) -> Void) {
        self.event = event
        self.onSave = onSave
        let sym = event.symbol
        _selectedRoot = State(initialValue: sym.root)
        _selectedQuality = State(initialValue: sym.quality)
        _selectedBass = State(initialValue: sym.bass)
    }

    private var previewSymbol: ChordSymbol {
        ChordSymbol(
            root: selectedRoot,
            quality: selectedQuality,
            bass: selectedBass == selectedRoot ? nil : selectedBass
        )
    }

    private let noteColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)
    private let qualityColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        NavigationStack {
            ZStack {
                BigNoteSceneBackground(accent: BigNotePalette.accent(forPitchClass: selectedRoot.rawValue))

                ScrollView {
                    VStack(spacing: 18) {
                        // Live chord preview + audition.
                        Button {
                            ChordSynthPlayer.shared.play(midiNotes: previewSymbol.auditionMidiNotes())
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("BAR \(event.barIndex)")
                                        .font(.caption.weight(.heavy))
                                        .foregroundStyle(Color.bigNoteGold)
                                    Text(previewSymbol.displayName())
                                        .font(.system(size: 40, weight: .black, design: .rounded))
                                        .foregroundStyle(.white)
                                    Text(previewSymbol.quality.readableName)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.65))
                                }
                                Spacer()
                                Image(systemName: "speaker.wave.2.circle.fill")
                                    .font(.system(size: 36))
                                    .foregroundStyle(Color.bigNoteCyan)
                            }
                            .glassCard(accent: BigNotePalette.accent(forPitchClass: selectedRoot.rawValue), cornerRadius: 22, padding: 18)
                        }
                        .buttonStyle(.plain)

                        // Root pitch class wells.
                        VStack(alignment: .leading, spacing: 10) {
                            Text("ROOT NOTE")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(.white.opacity(0.65))

                            LazyVGrid(columns: noteColumns, spacing: 8) {
                                ForEach(PitchClass.allCases) { pc in
                                    let isSelected = pc == selectedRoot
                                    Button(pc.sharpName) {
                                        selectedRoot = pc
                                    }
                                    .font(.subheadline.weight(.heavy))
                                    .frame(maxWidth: .infinity, minHeight: 42)
                                    .foregroundStyle(isSelected ? Color.bigNoteObsidian : .white)
                                    .background {
                                        if isSelected {
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(BigNotePalette.accent(forPitchClass: pc.rawValue))
                                        }
                                    }
                                    .shadedGlass(cornerRadius: 12, isFocused: isSelected, accent: BigNotePalette.accent(forPitchClass: pc.rawValue))
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .glassCard(cornerRadius: 22, padding: 16)

                        // Chord quality tiles.
                        VStack(alignment: .leading, spacing: 10) {
                            Text("CHORD QUALITY")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(.white.opacity(0.65))

                            LazyVGrid(columns: qualityColumns, spacing: 8) {
                                ForEach(ChordQuality.allCases) { quality in
                                    let isSelected = quality == selectedQuality
                                    Button(quality.displaySuffix.isEmpty ? "Maj" : quality.displaySuffix) {
                                        selectedQuality = quality
                                    }
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .foregroundStyle(isSelected ? Color.bigNoteObsidian : .white.opacity(0.9))
                                    .background {
                                        if isSelected {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.bigNoteGold)
                                        }
                                    }
                                    .shadedGlass(cornerRadius: 10, isFocused: isSelected, accent: .bigNoteGold)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .glassCard(cornerRadius: 22, padding: 16)

                        // Optional Slash Bass.
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("SLASH BASS (OPTIONAL)")
                                    .font(.caption.weight(.heavy))
                                    .foregroundStyle(.white.opacity(0.65))
                                Spacer()
                                if selectedBass != nil {
                                    Button("Clear Bass") { selectedBass = nil }
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Color.bigNoteCoral)
                                }
                            }

                            LazyVGrid(columns: noteColumns, spacing: 8) {
                                ForEach(PitchClass.allCases) { pc in
                                    let isSelected = pc == selectedBass
                                    Button("/\(pc.sharpName)") {
                                        selectedBass = (selectedBass == pc) ? nil : pc
                                    }
                                    .font(.caption.weight(.bold))
                                    .frame(maxWidth: .infinity, minHeight: 36)
                                    .foregroundStyle(isSelected ? Color.bigNoteObsidian : .white.opacity(0.82))
                                    .background {
                                        if isSelected {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.bigNoteCyan)
                                        }
                                    }
                                    .shadedGlass(cornerRadius: 10, isFocused: isSelected, accent: .bigNoteCyan)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .glassCard(cornerRadius: 22, padding: 16)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Edit Chord")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(previewSymbol)
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }
}
