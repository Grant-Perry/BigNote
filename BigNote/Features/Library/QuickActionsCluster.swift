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
        Array(repeating: GridItem(.flexible(), spacing: 12), count: isLandscape ? 4 : 2)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            actionTile(
                title: "Import File",
                subtitle: "Audio, Video, MIDI, XML",
                icon: "folder.badge.plus",
                accent: .bigNoteCyan,
                action: onImportFiles
            )
            actionTile(
                title: "Live Mic",
                subtitle: "Real-Time Chords",
                icon: "waveform.and.mic",
                accent: .bigNoteCoral,
                action: onOpenLiveMic
            )
            actionTile(
                title: "YouTube & Web",
                subtitle: "Spotify Auto-Match",
                icon: "play.rectangle.fill",
                accent: .bigNoteAmber,
                action: onOpenBrowse
            )
            actionTile(
                title: "Apple Music",
                subtitle: "Non-DRM Library",
                icon: "music.note",
                accent: .bigNoteViolet,
                action: onOpenAppleMusic
            )
        }
    }

    private func actionTile(
        title: String,
        subtitle: String,
        icon: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.22))
                        .frame(width: 42, height: 42)
                    Image(systemName: icon)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 72)
            .shadedGlass(cornerRadius: 18, accent: accent)
        }
        .buttonStyle(.plain)
    }
}
