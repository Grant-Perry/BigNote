//
//  ChordTimelineGridView.swift
//  BigNote
//

import SwiftUI

struct ChordTimelineGridView: View {
    let chords: [ChordEvent]
    let activeChordID: UUID?
    let transposeSemitones: Int
    let capoFret: Int
    let preferFlats: Bool
    var isLandscape: Bool = false
    var onSelectChord: (ChordEvent) -> Void
    var onEditChord: (ChordEvent) -> Void

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 10), count: isLandscape ? 6 : 4)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label("Chord Progression", systemImage: "square.grid.2x2.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.92))
                InfoCircleButton(topic: .chordGrid)
                Spacer()
                Text("Hold tile to edit")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.5))
            }

            if chords.isEmpty {
                ContentUnavailableView(
                    "No Chords Yet",
                    systemImage: "music.note",
                    description: Text("Import audio or capture with Live Mic to generate a bar grid.")
                )
                .frame(height: 120)
            } else {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(chords, id: \.id) { event in
                        let transposed = event.symbol.transposed(by: transposeSemitones)
                        let shown = capoFret > 0 ? transposed.shapeForCapo(capoFret) : transposed
                        let isActive = event.id == activeChordID
                        let tileAccent = BigNotePalette.accent(forPitchClass: shown.root.rawValue)
                        let topName = shown.root.displayName(preferFlats: preferFlats) + shown.quality.displaySuffix
                        let bassName = shown.effectiveBass.displayName(preferFlats: preferFlats)
                        let hasSlash = shown.bass != nil && shown.bass != shown.root

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("B\(event.barIndex)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(isActive ? tileAccent : .white.opacity(0.45))
                                Spacer()
                                if event.isUserEdited {
                                    Circle()
                                        .fill(Color.bigNoteGold)
                                        .frame(width: 5, height: 5)
                                }
                            }

                            Text(topName)
                                .font(.headline.weight(.heavy))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.68)

                            Text(hasSlash ? "/ \(bassName)" : "LH \(bassName)")
                                .font(.system(size: 10, weight: hasSlash ? .heavy : .semibold))
                                .foregroundStyle(hasSlash ? Color.bigNoteGold : Color.bigNoteGold.opacity(0.55))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
                        .shadedGlass(
                            cornerRadius: 14,
                            isFocused: isActive,
                            accent: tileAccent,
                            borderWidth: isActive ? 1.8 : 1
                        )
                        .scaleEffect(isActive ? 1.04 : 1.0)
                        .animation(.snappy(duration: 0.18), value: isActive)
                        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .onTapGesture {
                            onSelectChord(event)
                        }
                        .onLongPressGesture(minimumDuration: 0.35) {
                            onEditChord(event)
                        }
                        .accessibilityLabel("Bar \(event.barIndex), \(topName) over \(bassName)")
                        .accessibilityHint("Tap to jump here, or press and hold to edit chord")
                    }
                }
            }
        }
        .glassCard(accent: .bigNoteCyan, cornerRadius: 24, padding: 16)
    }
}
