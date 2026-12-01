//
//  PracticeControlsCard.swift
//  BigNote
//

import SwiftUI

struct PracticeControlsCard: View {
    @Binding var playbackRate: Float
    @Binding var pitchShiftSemitones: Int
    @Binding var isMetronomeEnabled: Bool
    let isLoopEnabled: Bool
    let hasLoopPoints: Bool
    var onSetA: () -> Void
    var onSetB: () -> Void
    var onClearLoop: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Label("Practice Lab", systemImage: "dial.medium.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.92))
                InfoCircleButton(topic: .practiceControls)
                Spacer()
                if playbackRate != 1.0 || pitchShiftSemitones != 0 {
                    Button("Reset") {
                        withAnimation(.snappy) {
                            playbackRate = 1.0
                            pitchShiftSemitones = 0
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.bigNoteGold)
                }
            }

            LazyVGrid(columns: columns, spacing: 12) {
                // Speed tile
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "gauge.with.needle")
                            .foregroundStyle(Color.bigNoteCyan)
                        Text("Speed")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer()
                        Text("\(Int((playbackRate * 100).rounded()))%")
                            .font(.subheadline.monospacedDigit().weight(.heavy))
                            .foregroundStyle(.white)
                    }

                    Slider(value: $playbackRate, in: 0.5...1.5, step: 0.05)
                        .tint(.bigNoteCyan)

                    HStack(spacing: 6) {
                        ForEach([0.75, 1.0, 1.25] as [Float], id: \.self) { preset in
                            Button("\(Int(preset * 100))%") {
                                playbackRate = preset
                            }
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(abs(playbackRate - preset) < 0.02 ? Color.bigNoteObsidian : .white.opacity(0.8))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background {
                                Capsule().fill(abs(playbackRate - preset) < 0.02 ? Color.bigNoteCyan : Color.white.opacity(0.1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(12)
                .shadedGlass(cornerRadius: 16, accent: .bigNoteCyan)

                // Transpose / Pitch Shift tile
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "arrow.up.arrow.down")
                            .foregroundStyle(Color.bigNoteViolet)
                        Text("Pitch")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer()
                        Text(pitchShiftSemitones >= 0 ? "+\(pitchShiftSemitones) st" : "\(pitchShiftSemitones) st")
                            .font(.subheadline.monospacedDigit().weight(.heavy))
                            .foregroundStyle(.white)
                    }

                    HStack(spacing: 8) {
                        Button {
                            pitchShiftSemitones = max(-6, pitchShiftSemitones - 1)
                        } label: {
                            Image(systemName: "minus")
                                .font(.headline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .foregroundStyle(.white)
                                .shadedGlass(cornerRadius: 10, accent: .bigNoteViolet)
                        }
                        .buttonStyle(.plain)

                        Button {
                            pitchShiftSemitones = min(6, pitchShiftSemitones + 1)
                        } label: {
                            Image(systemName: "plus")
                                .font(.headline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .foregroundStyle(.white)
                                .shadedGlass(cornerRadius: 10, accent: .bigNoteViolet)
                        }
                        .buttonStyle(.plain)
                    }

                    Text("Shifts audio & chords together")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.5))
                }
                .padding(12)
                .shadedGlass(cornerRadius: 16, accent: .bigNoteViolet)

                // A/B Section Loop tile
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "repeat")
                            .foregroundStyle(Color.bigNoteGold)
                        Text("A/B Loop")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer()
                        if hasLoopPoints {
                            Button("Clear", action: onClearLoop)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.bigNoteCoral)
                        }
                    }

                    HStack(spacing: 8) {
                        Button("Set A", action: onSetA)
                            .font(.caption.weight(.heavy))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(isLoopEnabled ? Color.bigNoteObsidian : .white)
                            .background {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isLoopEnabled ? Color.bigNoteGold : Color.white.opacity(0.1))
                            }
                            .buttonStyle(.plain)

                        Button("Set B", action: onSetB)
                            .font(.caption.weight(.heavy))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(isLoopEnabled ? Color.bigNoteObsidian : .white)
                            .background {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isLoopEnabled ? Color.bigNoteGold : Color.white.opacity(0.1))
                            }
                            .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .shadedGlass(cornerRadius: 16, isFocused: isLoopEnabled, accent: .bigNoteGold)

                // Beat-synced Click tile
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "metronome.fill")
                            .foregroundStyle(Color.bigNoteMint)
                        Text("Click Track")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                    }

                    Button {
                        isMetronomeEnabled.toggle()
                    } label: {
                        HStack {
                            Image(systemName: isMetronomeEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            Text(isMetronomeEnabled ? "Beat Click On" : "Beat Click Off")
                                .font(.caption.weight(.heavy))
                        }
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .foregroundStyle(isMetronomeEnabled ? Color.bigNoteObsidian : .white.opacity(0.85))
                        .background {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isMetronomeEnabled ? Color.bigNoteMint : Color.white.opacity(0.1))
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .shadedGlass(cornerRadius: 16, isFocused: isMetronomeEnabled, accent: .bigNoteMint)
            }
        }
        .glassCard(accent: .bigNoteViolet, cornerRadius: 24, padding: 16)
    }
}
