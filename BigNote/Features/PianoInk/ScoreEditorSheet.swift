//
//  ScoreEditorSheet.swift
//  BigNote
//

import SwiftUI

struct ScoreEditorSheet: View {
    let initialNumerator: Int
    let initialDenominator: Int
    let initialKeyRoot: PitchClass
    let initialKeyIsMinor: Bool
    let initialBPM: Double
    var onApply: (Int, Int, PitchClass, Bool, Double) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var numerator: Int
    @State private var denominator: Int
    @State private var keyRoot: PitchClass
    @State private var keyIsMinor: Bool
    @State private var bpm: Double

    private let commonMeters: [(num: Int, den: Int, label: String)] = [
        (4, 4, "4/4 Common"),
        (3, 4, "3/4 Waltz"),
        (2, 4, "2/4 March"),
        (6, 8, "6/8 Compound"),
        (5, 4, "5/4 Odd"),
        (12, 8, "12/8 Blues")
    ]

    init(
        initialNumerator: Int,
        initialDenominator: Int,
        initialKeyRoot: PitchClass,
        initialKeyIsMinor: Bool,
        initialBPM: Double,
        onApply: @escaping (Int, Int, PitchClass, Bool, Double) -> Void
    ) {
        self.initialNumerator = initialNumerator
        self.initialDenominator = initialDenominator
        self.initialKeyRoot = initialKeyRoot
        self.initialKeyIsMinor = initialKeyIsMinor
        self.initialBPM = initialBPM
        self.onApply = onApply
        _numerator = State(initialValue: initialNumerator)
        _denominator = State(initialValue: initialDenominator)
        _keyRoot = State(initialValue: initialKeyRoot)
        _keyIsMinor = State(initialValue: initialKeyIsMinor)
        _bpm = State(initialValue: initialBPM)
    }

    private var previewKeySpec: KeySignatureSpec {
        KeySignatureSpec.from(root: keyRoot, isMinor: keyIsMinor)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 1. Time Signature Correction (recomputes beat grid).
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Time Signature", systemImage: "metronome.fill")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(numerator)/\(denominator)")
                                .font(.subheadline.monospacedDigit().weight(.black))
                                .foregroundStyle(Color.bigNoteCyan)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .shadedGlass(cornerRadius: 10, accent: .bigNoteCyan)
                        }

                        Text("Changing the time signature recomputes the beat grid and measure barlines across the entire score.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.65))

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                            ForEach(commonMeters, id: \.label) { meter in
                                let selected = meter.num == numerator && meter.den == denominator
                                Button {
                                    numerator = meter.num
                                    denominator = meter.den
                                } label: {
                                    VStack(spacing: 3) {
                                        Text("\(meter.num)/\(meter.den)")
                                            .font(.headline.monospacedDigit().weight(.black))
                                        Text(meter.label.split(separator: " ").last.map(String.init) ?? "")
                                            .font(.caption2.weight(.semibold))
                                            .opacity(0.75)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 54)
                                    .foregroundStyle(selected ? Color.bigNoteObsidian : .white)
                                    .background {
                                        if selected {
                                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bigNoteCyan)
                                        }
                                    }
                                    .shadedGlass(cornerRadius: 14, isFocused: selected, accent: .bigNoteCyan)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .glassCard(accent: .bigNoteCyan, cornerRadius: 22, padding: 16)

                    // 2. Key Signature Correction (regenerates sharps/flats & Roman numerals).
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("Key Signature", systemImage: "music.note")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(previewKeySpec.displayName) • \(previewKeySpec.shortSummary)")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(Color.bigNoteGold)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .shadedGlass(cornerRadius: 10, accent: .bigNoteGold)
                        }

                        // Major / Minor mode switcher.
                        HStack(spacing: 10) {
                            modePill(title: "Major", isSelected: !keyIsMinor) { keyIsMinor = false }
                            modePill(title: "Minor", isSelected: keyIsMinor) { keyIsMinor = true }
                        }

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                            ForEach(PitchClass.allCases) { pc in
                                let spec = KeySignatureSpec.from(root: pc, isMinor: keyIsMinor)
                                let selected = pc == keyRoot
                                Button {
                                    keyRoot = pc
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(pc.displayName(preferFlats: spec.prefersFlats) + (keyIsMinor ? "m" : ""))
                                            .font(.subheadline.weight(.black))
                                        Text(spec.shortSummary)
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .opacity(0.75)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 46)
                                    .foregroundStyle(selected ? Color.bigNoteObsidian : .white)
                                    .background {
                                        if selected {
                                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.bigNoteGold)
                                        }
                                    }
                                    .shadedGlass(cornerRadius: 12, isFocused: selected, accent: .bigNoteGold)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .glassCard(accent: .bigNoteGold, cornerRadius: 22, padding: 16)

                    // 3. Tempo (BPM) Fine Adjustment.
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Score Tempo", systemImage: "gauge.with.dots.needle.67percent")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(Int(bpm.rounded())) BPM")
                                .font(.subheadline.monospacedDigit().weight(.black))
                                .foregroundStyle(Color.bigNoteMint)
                        }

                        Slider(value: $bpm, in: 44...210, step: 1)
                            .tint(.bigNoteMint)

                        HStack(spacing: 10) {
                            ShadedGlassButton(title: "÷2 Half", accent: .bigNoteMint) {
                                bpm = max(44, (bpm / 2.0).rounded())
                            }
                            ShadedGlassButton(title: "×2 Double", accent: .bigNoteMint) {
                                bpm = min(210, (bpm * 2.0).rounded())
                            }
                            Spacer()
                        }
                    }
                    .glassCard(accent: .bigNoteMint, cornerRadius: 22, padding: 16)
                }
                .padding(16)
            }
            .navigationTitle("Edit Score")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        onApply(numerator, denominator, keyRoot, keyIsMinor, bpm)
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func modePill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .foregroundStyle(isSelected ? Color.bigNoteObsidian : .white.opacity(0.85))
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.bigNoteGold)
                    }
                }
                .shadedGlass(cornerRadius: 12, isFocused: isSelected, accent: .bigNoteGold)
        }
        .buttonStyle(.plain)
    }
}
