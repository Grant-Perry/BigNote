//
//  InstrumentVoicingDeck.swift
//  BigNote
//

import SwiftUI

struct InstrumentVoicingDeck: View {
    let chord: ChordSymbol
    var bassPitchClass: PitchClass? = nil
    @Binding var selectedInstrument: InstrumentType
    @Binding var selectedTuning: InstrumentTuning
    @Binding var capoFret: Int
    var isLeftHanded: Bool
    var preferFlats: Bool = false
    var smartCapoRecommendation: CapoRecommendation?

    @AppStorage(InstrumentPreferences.storageKey) private var enabledInstrumentsRaw = InstrumentPreferences.defaultRawValue
    @State private var selectedVoicingIndex = 0

    private var enabledInstruments: [InstrumentType] {
        InstrumentPreferences.enabledInstruments(from: enabledInstrumentsRaw)
    }

    private var effectiveInstrument: InstrumentType {
        enabledInstruments.contains(selectedInstrument)
            ? selectedInstrument
            : (enabledInstruments.first ?? .piano)
    }

    private var shapedChord: ChordSymbol {
        effectiveInstrument.supportsCapo ? chord.shapeForCapo(capoFret) : chord
    }

    private var accent: Color {
        BigNotePalette.accent(forPitchClass: chord.root.rawValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header with Instrument Picker & Siri Circle-i.
            HStack(spacing: 8) {
                Label("Voicings & Fingering", systemImage: effectiveInstrument.systemImage)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.92))

                InfoCircleButton(topic: .instrumentVoicings)

                Spacer()

                if effectiveInstrument.isFretted {
                    Menu {
                        ForEach(effectiveInstrument.availableTunings) { preset in
                            Button {
                                selectedTuning = preset
                            } label: {
                                if preset.id == selectedTuning.id {
                                    Label(preset.name, systemImage: "checkmark")
                                } else {
                                    Text(preset.name)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(selectedTuning.name.components(separatedBy: " ").first ?? selectedTuning.name)
                                .font(.caption.weight(.semibold))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2)
                        }
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .shadedGlass(cornerRadius: 10, accent: accent)
                    }
                }
            }

            // Instrument selector pills (only shown when more than one instrument is enabled in Studio Settings).
            if enabledInstruments.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(enabledInstruments) { instrument in
                                let isSelected = instrument == effectiveInstrument
                                Button {
                                    withAnimation(.snappy(duration: 0.24)) {
                                        selectedInstrument = instrument
                                        selectedTuning = instrument.defaultTuning
                                        selectedVoicingIndex = 0
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: instrument.systemImage)
                                            .font(.caption.weight(.semibold))
                                        Text(instrument.displayName)
                                            .font(.caption.weight(.bold))
                                    }
                                    .foregroundStyle(isSelected ? Color.bigNoteObsidian : .white.opacity(0.86))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background {
                                        if isSelected {
                                            Capsule().fill(accent)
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

            // Smart Capo banner tile (for fretted instruments).
            if effectiveInstrument.supportsCapo, let rec = smartCapoRecommendation {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Capo Fret \(capoFret)")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(Color.bigNoteGold)
                            InfoCircleButton(topic: .smartCapo)
                        }
                        Text(rec.summary)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Spacer()

                    if rec.capoFret != capoFret {
                        ShadedGlassButton(
                            title: "Smart (\(rec.capoFret))",
                            systemImage: "sparkles",
                            accent: .bigNoteGold
                        ) {
                            withAnimation(.snappy) {
                                capoFret = rec.capoFret
                            }
                        }
                    }

                    Stepper("Capo", value: $capoFret, in: 0...7)
                        .labelsHidden()
                        .tint(.bigNoteGold)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .shadedGlass(cornerRadius: 14, accent: .bigNoteGold)
            }

            // Swipeable Diagram Stage.
            if effectiveInstrument == .piano {
                let voicings = ChordVoicingSolver.pianoVoicings(for: chord)
                TabView(selection: $selectedVoicingIndex) {
                    ForEach(Array(voicings.enumerated()), id: \.element.id) { index, voicing in
                        PianoDiagramView(
                            voicing: voicing,
                            bassPitchClass: bassPitchClass ?? chord.effectiveBass,
                            accent: accent,
                            preferFlats: preferFlats
                        ) {
                            let bassMidi = 36 + (bassPitchClass ?? chord.effectiveBass).rawValue
                            let combined = ([bassMidi] + voicing.midiNotes.map { $0 < 48 ? $0 + 12 : $0 }).sorted()
                            ChordSynthPlayer.shared.play(midiNotes: combined)
                        }
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
                .frame(height: 205)
            } else {
                let voicings = ChordVoicingSolver.frettedVoicings(for: shapedChord, tuning: selectedTuning)
                if voicings.isEmpty {
                    ContentUnavailableView(
                        "No Voicing Found",
                        systemImage: effectiveInstrument.systemImage,
                        description: Text("Try switching tuning or capo position.")
                    )
                    .frame(height: 180)
                } else {
                    TabView(selection: $selectedVoicingIndex) {
                        ForEach(Array(voicings.enumerated()), id: \.element.id) { index, voicing in
                            FretboardDiagramView(
                                voicing: voicing,
                                tuning: selectedTuning,
                                accent: accent,
                                capoFret: capoFret,
                                isLeftHanded: isLeftHanded
                            ) {
                                let sounded = voicing.midiNotes.map { $0 + capoFret }
                                ChordSynthPlayer.shared.play(midiNotes: sounded)
                            }
                            .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .automatic))
                    .frame(height: 224)
                }
            }
        }
        .glassCard(accent: accent, cornerRadius: 24, padding: 16)
        .onChange(of: chord) {
            selectedVoicingIndex = 0
        }
        .onChange(of: enabledInstrumentsRaw) {
            if !enabledInstruments.contains(selectedInstrument), let fallback = enabledInstruments.first {
                selectedInstrument = fallback
                selectedTuning = fallback.defaultTuning
                selectedVoicingIndex = 0
            }
        }
        .onAppear {
            if !enabledInstruments.contains(selectedInstrument), let fallback = enabledInstruments.first {
                selectedInstrument = fallback
                selectedTuning = fallback.defaultTuning
            }
        }
    }
}
