//
//  HeroChordStageView.swift
//  BigNote
//

import SwiftUI

struct HeroChordStageView: View {
    let activeChord: ChordSymbol?
    let nextChord: ChordSymbol?
    let barNumber: Int
    let beatInBar: Int
    let beatsPerBar: Int
    let confidence: Double
    let keyDisplay: String
    let bpm: Double
    let capoFret: Int
    let preferFlats: Bool
    var isCompactLandscape: Bool = false
    var onAudition: () -> Void

    private var accent: Color {
        if let root = activeChord?.root {
            return BigNotePalette.accent(forPitchClass: root.rawValue)
        }
        return .bigNoteCyan
    }

    var body: some View {
        VStack(spacing: isCompactLandscape ? 10 : 14) {
            // Top metric cluster (Key • BPM • Beat dots).
            HStack(spacing: 6) {
                let compactKey = isCompactLandscape
                    ? keyDisplay.replacingOccurrences(of: " Major", with: " Maj")
                    : keyDisplay
                Label(compactKey, systemImage: "music.quarternote.3")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .shadedGlass(cornerRadius: 10, accent: accent)

                Label("\(Int(bpm.rounded())) BPM", systemImage: "metronome.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .shadedGlass(cornerRadius: 10, accent: .bigNoteGold)

                Spacer(minLength: 4)

                // Beat pulse indicator dots.
                HStack(spacing: 5) {
                    ForEach(1...max(1, beatsPerBar), id: \.self) { beat in
                        Circle()
                            .fill(beat == beatInBar ? accent : Color.white.opacity(0.22))
                            .frame(width: beat == 1 ? 8 : 6, height: beat == 1 ? 8 : 6)
                            .scaleEffect(beat == beatInBar ? 1.25 : 1.0)
                            .animation(.snappy(duration: 0.14), value: beatInBar)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .shadedGlass(cornerRadius: 10, accent: accent)
            }

            // Centerpiece Hero Chord with explicit Top + Bottom (LH Bass) notation + Next Chord preview.
            HStack(alignment: .center, spacing: 12) {
                Button(action: onAudition) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("BAR \(max(1, barNumber))")
                                .font(.caption2.weight(.heavy))
                                .tracking(1.2)
                                .foregroundStyle(accent)
                            if capoFret > 0 {
                                Text("• CAPO \(capoFret)")
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(Color.bigNoteGold)
                            }
                        }

                        if let chord = activeChord {
                            let displayChord = capoFret > 0 ? chord.shapeForCapo(capoFret) : chord
                            let topName = displayChord.root.displayName(preferFlats: preferFlats) + displayChord.quality.displaySuffix
                            let bassName = displayChord.effectiveBass.displayName(preferFlats: preferFlats)

                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(topName)
                                    .font(.system(size: isCompactLandscape ? 42 : 52, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                    .contentTransition(.numericText())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.55)

                                Text("/ \(bassName)")
                                    .font(.system(size: isCompactLandscape ? 24 : 28, weight: .heavy, design: .rounded))
                                    .foregroundStyle(Color.bigNoteGold)
                                    .lineLimit(1)
                            }

                            HStack(spacing: 6) {
                                Text("LH Bass: \(bassName)")
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(Color.bigNoteObsidian)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.bigNoteGold))

                                Text(displayChord.quality.readableName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.68))
                                    .lineLimit(1)
                            }
                        } else {
                            Text("—")
                                .font(.system(size: 46, weight: .black, design: .rounded))
                                .foregroundStyle(.white.opacity(0.4))
                            Text("Tap Play to begin")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Current chord \(activeChord?.displayName(preferFlats: preferFlats) ?? "none")")
                .accessibilityHint("Tap to audition this chord")

                // Right column: Next chord tile + confidence pill.
                VStack(spacing: 6) {
                    if let nextChord {
                        let nextDisplay = capoFret > 0 ? nextChord.shapeForCapo(capoFret) : nextChord
                        VStack(spacing: 2) {
                            Text("NEXT")
                                .font(.system(size: 9, weight: .heavy))
                                .tracking(1.0)
                                .foregroundStyle(.white.opacity(0.5))
                            Text(nextDisplay.displayName(preferFlats: preferFlats))
                                .font(.headline.weight(.heavy))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                        .frame(width: 78, height: 50)
                        .shadedGlass(cornerRadius: 14, accent: BigNotePalette.accent(forPitchClass: nextChord.root.rawValue))
                    }

                    HStack(spacing: 4) {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.caption2)
                            .foregroundStyle(accent)
                        Text("\(Int((confidence * 100).rounded()))%")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.78))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .shadedGlass(cornerRadius: 10, accent: accent)
                }
            }
        }
        .glassCard(accent: accent, cornerRadius: 24, padding: isCompactLandscape ? 14 : 18)
        .animation(.snappy(duration: 0.22), value: activeChord)
    }
}
