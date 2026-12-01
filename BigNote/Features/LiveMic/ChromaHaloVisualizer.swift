//
//  ChromaHaloVisualizer.swift
//  BigNote
//

import SwiftUI

struct ChromaHaloVisualizer: View {
    let chromaBins: [Float]
    let currentChord: ChordSymbol?
    let bassPitchClass: PitchClass?
    let inputLevel: Float
    let isListening: Bool
    var preferFlats: Bool = false
    var size: CGFloat = 264
    var onToggleListen: () -> Void

    private var accent: Color {
        if let root = currentChord?.root {
            return BigNotePalette.accent(forPitchClass: root.rawValue)
        }
        return isListening ? .bigNoteCyan : .bigNoteGold
    }

    private var effectiveBass: PitchClass? {
        bassPitchClass ?? currentChord?.effectiveBass
    }

    var body: some View {
        let orbDiameter = size * 0.50

        ZStack {
            // Radial 12-pitch-class live chromagram bars + Solar Gold marker on the Left-Hand Bass note.
            Canvas { ctx, canvasSize in
                let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                let radius = min(canvasSize.width, canvasSize.height) / 2
                let innerRadius = radius * 0.56
                let maxBarLength = radius * 0.21
                let labelR = radius * 0.89

                for i in 0..<12 {
                    let angle = (Double(i) / 12.0) * 2.0 * .pi - .pi / 2.0
                    let energy = i < chromaBins.count ? CGFloat(min(1, max(0, chromaBins[i]))) : 0
                    let barLen = max(6, radius * 0.06) + energy * maxBarLength
                    let x1 = center.x + CGFloat(cos(angle)) * innerRadius
                    let y1 = center.y + CGFloat(sin(angle)) * innerRadius
                    let x2 = center.x + CGFloat(cos(angle)) * (innerRadius + barLen)
                    let y2 = center.y + CGFloat(sin(angle)) * (innerRadius + barLen)

                    var path = Path()
                    path.move(to: CGPoint(x: x1, y: y1))
                    path.addLine(to: CGPoint(x: x2, y: y2))

                    let isBassPC = isListening && effectiveBass?.rawValue == i
                    let pcColor = isBassPC ? Color.bigNoteGold : BigNotePalette.accent(forPitchClass: i)
                    ctx.stroke(
                        path,
                        with: .color(isListening ? pcColor.opacity(0.35 + Double(energy) * 0.65) : Color.white.opacity(0.14)),
                        style: StrokeStyle(lineWidth: isBassPC ? 7.5 : 5.5, lineCap: .round)
                    )

                    let lx = center.x + CGFloat(cos(angle)) * labelR
                    let ly = center.y + CGFloat(sin(angle)) * labelR
                    let pcName = PitchClass(rawValue: i)?.displayName(preferFlats: preferFlats) ?? ""

                    if isBassPC {
                        let badge = Path(ellipseIn: CGRect(x: lx - 10, y: ly - 10, width: 20, height: 20))
                        ctx.fill(badge, with: .color(Color.bigNoteGold.opacity(0.28)))
                        ctx.stroke(badge, with: .color(Color.bigNoteGold), lineWidth: 1.2)
                    }

                    let lbl = Text(pcName)
                        .font(.system(size: size < 210 ? 9 : 10, weight: (energy > 0.35 || isBassPC) ? .heavy : .semibold))
                        .foregroundStyle(isBassPC ? Color.bigNoteGold : (energy > 0.35 ? pcColor : Color.white.opacity(0.45)))
                    ctx.draw(lbl, at: CGPoint(x: lx, y: ly))
                }
            }
            .frame(width: size, height: size)

            // Central sculpted Mic / Top-Bottom Chord Orb.
            Button(action: onToggleListen) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    accent.opacity(isListening ? 0.36 : 0.18),
                                    Color.bigNoteObsidian.opacity(0.92)
                                ],
                                center: .center,
                                startRadius: 10,
                                endRadius: orbDiameter * 0.55
                            )
                        )
                        .frame(width: orbDiameter, height: orbDiameter)
                        .scaleEffect(isListening ? 1.0 + CGFloat(inputLevel) * 0.08 : 1.0)
                        .animation(.easeOut(duration: 0.12), value: inputLevel)
                        .overlay {
                            if isListening {
                                Circle()
                                    .strokeBorder(accent, lineWidth: 2.5)
                                    .shadow(color: accent.opacity(0.7), radius: 14)
                            } else {
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1.5)
                            }
                        }

                    VStack(spacing: 4) {
                        if let chord = currentChord, isListening {
                            let topName = chord.root.displayName(preferFlats: preferFlats) + chord.quality.displaySuffix
                            Text(topName)
                                .font(.system(size: size * 0.155, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.55)
                                .padding(.horizontal, 12)

                            // Prominent Bottom / Left-Hand Note indicator inside the orb!
                            if let bass = effectiveBass {
                                HStack(spacing: 4) {
                                    Text("LH")
                                        .font(.system(size: 9, weight: .heavy))
                                        .foregroundStyle(Color.bigNoteObsidian)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color.bigNoteGold))

                                    Text("/ \(bass.displayName(preferFlats: preferFlats))")
                                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                                        .foregroundStyle(Color.bigNoteGold)
                                }
                            }

                            Text(chord.quality.readableName)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(accent)
                                .lineLimit(1)
                        } else {
                            Image(systemName: isListening ? "waveform" : "mic.fill")
                                .font(.system(size: 34, weight: .bold))
                                .foregroundStyle(accent)
                                .symbolEffect(.variableColor.iterative, isActive: isListening)
                            Text(isListening ? "Listening…" : "Tap to Listen")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isListening ? "Stop Live Microphone Detection" : "Start Live Microphone Detection")
        }
        .frame(maxWidth: .infinity)
    }
}
