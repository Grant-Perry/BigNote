//
//  SongCardView.swift
//  BigNote
//

import SwiftUI

struct SongCardView: View {
    let song: Song
    var isManaging: Bool = false
    var isSelected: Bool = false
    var onOpen: () -> Void
    var onToggleSelect: () -> Void
    var onToggleFavorite: () -> Void
    var onRename: () -> Void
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
        ZStack(alignment: .top) {
            Button {
                if isManaging {
                    onToggleSelect()
                } else {
                    onOpen()
                }
            } label: {
                cardBody
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(song.title) by \(song.artist)")
            .accessibilityHint(isManaging ? (isSelected ? "Selected for removal" : "Tap to select") : "Opens song player")

            // Sibling overlay controls so corner buttons never nest inside the card Button.
            topControlsOverlay
                .padding(.top, 16)
                .padding(.horizontal, 16)
        }
        .contextMenu {
            Button(song.isFavorite ? "Unfavorite" : "Favorite", systemImage: song.isFavorite ? "heart.slash" : "heart") {
                onToggleFavorite()
            }
            Button("Rename", systemImage: "pencil") {
                onRename()
            }
            Divider()
            Button("Remove Recording", systemImage: "trash", role: .destructive) {
                onDelete()
            }
        }
    }

    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 9) {
            // Sculptural gradient + mini-waveform art header.
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(BigNotePalette.songCardGradient(seed: song.colorSeed))
                    .frame(height: 82)

                // Mini waveform silhouette.
                Canvas { ctx, size in
                    let bars = song.waveformSamples.isEmpty ? Array(repeating: Float(0.45), count: 28) : Array(song.waveformSamples.prefix(36))
                    let step = size.width / CGFloat(max(1, bars.count))
                    let midY = size.height * 0.68
                    for i in 0..<bars.count {
                        let h = max(4, CGFloat(bars[i]) * 32)
                        let rect = CGRect(x: CGFloat(i) * step + 1, y: midY - h / 2, width: max(2, step * 0.55), height: h)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(Color.white.opacity(0.32)))
                    }
                }
                .frame(height: 82)
            }

            VStack(alignment: .leading, spacing: 2) {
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
            HStack(spacing: 5) {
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
                    .lineLimit(1)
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
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .shadedGlass(
            cornerRadius: 20,
            isFocused: isManaging && isSelected,
            accent: isSelected ? .bigNoteCoral : accent
        )
    }

    private var topControlsOverlay: some View {
        HStack(spacing: 5) {
            if isManaging {
                Button(action: onToggleSelect) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(isSelected ? Color.bigNoteCoral : .white.opacity(0.85))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSelected ? "Deselect \(song.title)" : "Select \(song.title)")
            } else {
                HStack(spacing: 4) {
                    Image(systemName: song.sourceType.systemImage)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.black.opacity(0.4)))

                    if song.sourceType == .studioDemo {
                        Text("DEMO")
                            .font(.system(size: 8.5, weight: .heavy))
                            .foregroundStyle(Color.bigNoteObsidian)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(Color.bigNoteGold))
                    }
                }
            }

            Spacer(minLength: 4)

            if isManaging {
                Button(action: onDelete) {
                    Image(systemName: "trash.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.bigNoteCoral))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(song.title)")
            } else {
                HStack(spacing: 4) {
                    Button(action: onToggleFavorite) {
                        Image(systemName: song.isFavorite ? "heart.fill" : "heart")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(song.isFavorite ? Color.bigNoteCoral : .white.opacity(0.88))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.black.opacity(0.4)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(song.isFavorite ? "Remove from Favorites" : "Add to Favorites")

                    Menu {
                        Button(
                            song.isFavorite ? "Unfavorite" : "Favorite",
                            systemImage: song.isFavorite ? "heart.slash" : "heart"
                        ) {
                            onToggleFavorite()
                        }
                        Button("Rename", systemImage: "pencil") {
                            onRename()
                        }
                        Divider()
                        Button("Remove Recording", systemImage: "trash", role: .destructive) {
                            onDelete()
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.88))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.black.opacity(0.4)))
                    }
                    .accessibilityLabel("More actions for \(song.title)")
                }
            }
        }
    }
}
