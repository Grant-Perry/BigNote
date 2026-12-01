//
//  PianoRollView.swift
//  BigNote
//

import SwiftUI

struct PianoRollView: View {
    let notes: [MidiNoteEvent]
    let currentTime: Double
    let duration: Double
    var onExportMIDI: () -> Void
    var onSeek: (Double) -> Void

    private var pitchBounds: (min: Int, max: Int) {
        let pitches = notes.map(\.midiPitch)
        let low = max(24, (pitches.min() ?? 48) - 2)
        let high = min(96, (pitches.max() ?? 72) + 2)
        return (low, max(low + 12, high))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Label("Midify • Piano Roll", systemImage: "pianokeys")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                InfoCircleButton(topic: .midify)
                Spacer()
                Text("\(notes.count) notes")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.bigNoteMint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .shadedGlass(cornerRadius: 10, accent: .bigNoteMint)
            }

            if notes.isEmpty {
                ContentUnavailableView(
                    "No MIDI Notes Extracted",
                    systemImage: "pianokeys",
                    description: Text("Import an audio file or demo track to transcribe polyphonic MIDI notes.")
                )
                .frame(height: 170)
            } else {
                let bounds = pitchBounds
                let pitchSpan = max(1, bounds.max - bounds.min + 1)
                let totalDur = max(1, duration)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Canvas { ctx, size in
                            let rowH = size.height / CGFloat(pitchSpan)

                            // Subtle horizontal pitch grid lines.
                            for p in bounds.min...bounds.max {
                                let row = bounds.max - p
                                let y = CGFloat(row) * rowH
                                let pc = ((p % 12) + 12) % 12
                                if pc == 0 {
                                    var path = Path()
                                    path.move(to: CGPoint(x: 0, y: y))
                                    path.addLine(to: CGPoint(x: size.width, y: y))
                                    ctx.stroke(path, with: .color(Color.white.opacity(0.14)), lineWidth: 0.8)
                                }
                            }

                            // MIDI Note bars.
                            for note in notes {
                                let x = CGFloat(note.startTime / totalDur) * size.width
                                let w = max(4, CGFloat(note.duration / totalDur) * size.width)
                                let row = bounds.max - note.midiPitch
                                let y = CGFloat(row) * rowH + 1
                                let rect = CGRect(x: x, y: y, width: w, height: max(4, rowH - 2))
                                let isPlayingNow = currentTime >= note.startTime && currentTime <= (note.startTime + note.duration)
                                let pcColor = BigNotePalette.accent(forPitchClass: note.midiPitch % 12)
                                ctx.fill(
                                    Path(roundedRect: rect, cornerRadius: 3),
                                    with: .color(isPlayingNow ? Color.white : pcColor.opacity(0.85))
                                )
                            }
                        }

                        // Playhead line.
                        let headX = CGFloat(max(0, min(1, currentTime / totalDur))) * geo.size.width
                        Rectangle()
                            .fill(Color.bigNoteMint)
                            .frame(width: 2, height: geo.size.height)
                            .shadow(color: .bigNoteMint, radius: 4)
                            .offset(x: headX)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { loc in
                        let frac = max(0, min(1, Double(loc.x / max(1, geo.size.width))))
                        onSeek(frac * totalDur)
                    }
                }
                .frame(height: 196)
                .padding(10)
                .shadedGlass(cornerRadius: 18, accent: .bigNoteMint)

                Button(action: onExportMIDI) {
                    Label("Export Standard MIDI File (.mid)", systemImage: "arrow.down.doc.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .foregroundStyle(Color.bigNoteObsidian)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bigNoteMint))
                }
                .buttonStyle(.plain)
            }
        }
        .glassCard(accent: .bigNoteMint, cornerRadius: 24, padding: 18)
    }
}
