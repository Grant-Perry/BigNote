//
//  QuickActionsCluster.swift
//  BigNote
//

import SwiftUI

struct QuickActionsCluster: View {
    var isLandscape: Bool = false
    var onImportFiles: () -> Void
    var onOpenLiveMic: () -> Void
    var onOpenBrowse: () -> Void
    var onOpenAppleMusic: () -> Void

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: isLandscape ? 4 : 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Label("Start a Song", systemImage: "wand.and.stars")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                    InfoCircleButton(topic: .library)
                    Spacer(minLength: 0)
                }

                Text("Pick a source to extract chords, key, tempo, and sheet music.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                actionTile(
                    title: "Live Mic",
                    subtitle: "Listen & detect live",
                    icon: "waveform.and.mic",
                    accent: .bigNoteCoral,
                    action: onOpenLiveMic
                )
                actionTile(
                    title: "Import File",
                    subtitle: "Audio, video, MIDI",
                    icon: "folder.badge.plus",
                    accent: .bigNoteCyan,
                    action: onImportFiles
                )
                actionTile(
                    title: "YouTube & Web",
                    subtitle: "Capture web audio",
                    icon: "play.rectangle.fill",
                    accent: .bigNoteAmber,
                    action: onOpenBrowse
                )
                actionTile(
                    title: "Apple Music",
                    subtitle: "From your library",
                    icon: "music.note",
                    accent: .bigNoteViolet,
                    action: onOpenAppleMusic
                )
            }
        }
        .glassCard(accent: .bigNoteCyan, cornerRadius: 24, padding: 16)
    }

    private func actionTile(
        title: String,
        subtitle: String,
        icon: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    ZStack {
                        Circle()
                            .fill(accent.opacity(0.22))
                            .frame(width: 34, height: 34)
                        Image(systemName: icon)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(accent)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white.opacity(0.32))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                    Text(subtitle)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .shadedGlass(cornerRadius: 18, accent: accent)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(subtitle)")
    }
}
