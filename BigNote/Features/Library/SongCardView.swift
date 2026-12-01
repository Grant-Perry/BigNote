//
//  SongCardView.swift
//  BigNote
//

import SwiftUI

struct SongCardView: View {
    let song: Song
    var onToggleFavorite: () -> Void
    var onDelete: () -> Void

    private var accent: Color {
        BigNotePalette.accent(forPitchClass: song.colorSeed)
    }

    private var previewChords: [String] {
        let unique = song.sortedChords.reduce(into: [String]()) { acc, ev in
            let name = ev.symbol.transposed(by: song.transposeSemitones).displayName()
            if !acc.contains(name) { acc.append(name) }
        }
        return Array(unique.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Sculptural gradient + mini-waveform art header.
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(BigNotePalette.songCardGradient(seed: song.colorSeed))
                    .frame(height: 86)

                // Mini waveform silhouette.
                Canvas { ctx, size in
                    let bars = song.waveformSamples.isEmpty ? Array(repeating: Float(0.45), count: 28) : Array(song.waveformSamples.prefix(36))
                    let step = size.width / CGFloat(max(1, bars.count))
                    let midY = size.height * 0.68
                    for i in 0..<bars.count {
                        let h = max(4, CGFloat(bars[i]) * 34)
                        let rect = CGRect(x: CGFloat(i) * step + 1, y: midY - h / 2, width: max(2, step * 0.55), height: h)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(Color.white.opacity(0.32)))
                    }
                }
                .frame(height: 86)

                HStack {
                    Image(systemName: song.sourceType.systemImage)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Circle().fill(Color.black.opacity(0.35)))

                    Spacer()

                    Button(action: onToggleFavorite) {
                        Image(systemName: song.isFavorite ? "heart.fill" : "heart")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(song.isFavorite ? Color.bigNoteCoral : .white.opacity(0.85))
                            .padding(6)
                            .background(Circle().fill(Color.black.opacity(0.35)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(song.isFavorite ? "Remove from Favorites" : "Add to Favorites")
                }
                .padding(8)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(song.artist)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }

            // Key & BPM metric badges.
            HStack(spacing: 6) {
                Text(song.keyDisplayString.replacingOccurrences(of: " Major", with: ""))
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .shadedGlass(cornerRadius: 7, accent: accent)

                Text("\(Int(song.bpm.rounded())) BPM")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .shadedGlass(cornerRadius: 7, accent: .bigNoteGold)
            }

            // Top chord chips.
            if !previewChords.isEmpty {
                HStack(spacing: 4) {
                    ForEach(previewChords, id: \.self) { name in
                        Text(name)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.82))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .lineLimit(1)
                    }
                }
            }
        }
        .glassCard(accent: accent, cornerRadius: 22, padding: 12)
        .contextMenu {
            Button(song.isFavorite ? "Unfavorite" : "Favorite", systemImage: song.isFavorite ? "heart.slash" : "heart") {
                onToggleFavorite()
            }
            Button("Delete Song", systemImage: "trash", role: .destructive) {
                onDelete()
            }
        }
    }
}
