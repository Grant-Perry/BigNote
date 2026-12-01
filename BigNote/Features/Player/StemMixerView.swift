//
//  StemMixerView.swift
//  BigNote
//

import SwiftUI

struct StemMixerView: View {
    @Binding var mixer: StemMixerState
    var isLandscape: Bool = false
    var onExportMix: () -> Void

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: isLandscape ? 4 : 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Label("4-Stem Studio Mixer", systemImage: "slider.vertical.3")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                InfoCircleButton(topic: .stemMixer)
                Spacer()
                Button("Reset") {
                    withAnimation(.snappy) { mixer.reset() }
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.bigNoteGold)
            }

            LazyVGrid(columns: columns, spacing: 12) {
                stemTile(for: .vocals, channel: $mixer.vocals)
                stemTile(for: .drums, channel: $mixer.drums)
                stemTile(for: .bass, channel: $mixer.bass)
                stemTile(for: .other, channel: $mixer.other)
            }

            // Quick studio presets (Karaoke / Backing Track / Bass Isolate).
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    presetPill("Full Mix", icon: "waveform") {
                        mixer.reset()
                    }
                    presetPill("Karaoke (No Vox)", icon: "mic.slash.fill") {
                        mixer.reset()
                        mixer.vocals.isMuted = true
                    }
                    presetPill("Solo Vocals", icon: "mic.fill") {
                        mixer.reset()
                        mixer.vocals.isSolo = true
                    }
                    presetPill("Bass & Drums", icon: "drum.fill") {
                        mixer.reset()
                        mixer.bass.isSolo = true
                        mixer.drums.isSolo = true
                    }
                }
            }

            Button(action: onExportMix) {
                Label("Export Mixed Stems as WAV", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .foregroundStyle(Color.bigNoteObsidian)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bigNoteViolet))
            }
            .buttonStyle(.plain)
        }
        .glassCard(accent: .bigNoteViolet, cornerRadius: 24, padding: 18)
    }

    private func stemColor(for kind: StemKind) -> Color {
        switch kind {
        case .vocals: .bigNoteCoral
        case .drums: .bigNoteGold
        case .bass: .bigNoteViolet
        case .other: .bigNoteCyan
        }
    }

    @ViewBuilder
    private func stemTile(for kind: StemKind, channel: Binding<StemChannelState>) -> some View {
        let color = stemColor(for: kind)
        let state = channel.wrappedValue
        let effective = mixer.effectiveGain(for: kind)

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: kind.systemImage)
                    .font(.headline)
                    .foregroundStyle(color)
                Text(kind.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(Int((effective * 100).rounded()))%")
                    .font(.caption.monospacedDigit().weight(.heavy))
                    .foregroundStyle(.white.opacity(0.75))
            }

            // Visual meter bar.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.1))
                    Capsule()
                        .fill(color)
                        .frame(width: max(4, geo.size.width * CGFloat(min(1, effective))))
                        .animation(.snappy(duration: 0.16), value: effective)
                }
            }
            .frame(height: 8)

            Slider(value: channel.volume, in: 0...1.25)
                .tint(color)

            HStack(spacing: 8) {
                Button {
                    channel.wrappedValue.isSolo.toggle()
                    if channel.wrappedValue.isSolo { channel.wrappedValue.isMuted = false }
                } label: {
                    Text("SOLO")
                        .font(.caption2.weight(.heavy))
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .foregroundStyle(state.isSolo ? Color.bigNoteObsidian : .white.opacity(0.8))
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(state.isSolo ? Color.bigNoteGold : Color.white.opacity(0.1))
                        }
                }
                .buttonStyle(.plain)

                Button {
                    channel.wrappedValue.isMuted.toggle()
                    if channel.wrappedValue.isMuted { channel.wrappedValue.isSolo = false }
                } label: {
                    Text("MUTE")
                        .font(.caption2.weight(.heavy))
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .foregroundStyle(state.isMuted ? .white : .white.opacity(0.8))
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(state.isMuted ? Color.bigNoteCoral : Color.white.opacity(0.1))
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .shadedGlass(cornerRadius: 18, isFocused: state.isSolo, accent: color)
        .opacity(state.isMuted ? 0.65 : 1.0)
    }

    private func presetPill(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .shadedGlass(cornerRadius: 12, accent: .bigNoteViolet)
        }
        .buttonStyle(.plain)
    }
}
