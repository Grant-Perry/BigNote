//
//  PianoDiagramView.swift
//  BigNote
//

import SwiftUI

struct PianoDiagramView: View {
    let voicing: PianoVoicing
    var bassPitchClass: PitchClass?
    var accent: Color = .bigNoteCyan
    var preferFlats: Bool = false
    var onAudition: (() -> Void)?

    // Full 3 octaves: C2 (36) through B4 (71) so Left-Hand bass + Right-Hand chord voicing both shine clearly!
    private let startMidi = 36
    private let endMidi = 71

    private var whiteMidis: [Int] {
        (startMidi...endMidi).filter { !Self.isBlackKey($0) }
    }

    private var leftHandMidi: Int {
        if let bassPC = bassPitchClass {
            return 36 + bassPC.rawValue
        }
        let pc = PitchClass.from(midiNote: voicing.rootMidiNote)
        return 36 + pc.rawValue
    }

    private static func isBlackKey(_ midi: Int) -> Bool {
        let pc = ((midi % 12) + 12) % 12
        return [1, 3, 6, 8, 10].contains(pc)
    }

    var body: some View {
        let rhNotes = Set(voicing.midiNotes.map { $0 < 48 ? $0 + 12 : $0 })
        let lhMidi = leftHandMidi
        let lhName = PitchClass.from(midiNote: lhMidi).displayName(preferFlats: preferFlats)
        let rhNames = rhNotes.sorted().map { PitchClass.from(midiNote: $0).displayName(preferFlats: preferFlats) }

        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(voicing.label)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)

                Spacer()

                HStack(spacing: 5) {
                    Text("LH \(lhName)")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Color.bigNoteObsidian)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.bigNoteGold))

                    Text("RH \(rhNames.joined(separator: " "))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 4)

            Canvas { context, size in
                let whites = whiteMidis
                let keyWidth = size.width / CGFloat(whites.count)
                let whiteHeight = size.height
                let blackWidth = keyWidth * 0.66
                let blackHeight = size.height * 0.61

                // Draw white keys.
                for (index, midi) in whites.enumerated() {
                    let rect = CGRect(
                        x: CGFloat(index) * keyWidth + 0.75,
                        y: 0,
                        width: max(2, keyWidth - 1.5),
                        height: whiteHeight
                    )
                    let path = Path(roundedRect: rect, cornerRadius: 4)
                    let isLH = (midi == lhMidi)
                    let isRH = rhNotes.contains(midi)

                    if isLH {
                        context.fill(path, with: .color(Color.bigNoteGold))
                    } else if isRH {
                        context.fill(path, with: .color(accent))
                    } else {
                        context.fill(path, with: .color(Color.white.opacity(0.90)))
                    }
                    context.stroke(path, with: .color(Color.black.opacity(0.35)), lineWidth: 0.7)

                    if isLH || isRH {
                        let label = Text(PitchClass.from(midiNote: midi).displayName(preferFlats: preferFlats))
                            .font(.system(size: 8.5, weight: .heavy))
                            .foregroundStyle(Color.bigNoteObsidian)
                        context.draw(label, at: CGPoint(x: rect.midX, y: rect.maxY - 11))
                    }
                }

                // Draw black keys layered on top.
                for (index, midi) in whites.enumerated() {
                    let nextMidi = midi + 1
                    guard nextMidi <= endMidi, Self.isBlackKey(nextMidi) else { continue }
                    let x = CGFloat(index + 1) * keyWidth - blackWidth / 2
                    let rect = CGRect(x: x, y: 0, width: blackWidth, height: blackHeight)
                    let path = Path(roundedRect: rect, cornerRadius: 3.5)
                    let isLH = (nextMidi == lhMidi)
                    let isRH = rhNotes.contains(nextMidi)

                    if isLH {
                        context.fill(path, with: .color(Color.bigNoteGold))
                        context.stroke(path, with: .color(.white.opacity(0.85)), lineWidth: 1)
                    } else if isRH {
                        context.fill(path, with: .color(accent))
                        context.stroke(path, with: .color(.white.opacity(0.8)), lineWidth: 1)
                    } else {
                        context.fill(path, with: .color(Color(red: 0.08, green: 0.09, blue: 0.14)))
                        context.stroke(path, with: .color(.white.opacity(0.14)), lineWidth: 0.6)
                    }
                }
            }
            .frame(height: 132)
            .contentShape(Rectangle())
            .onTapGesture {
                onAudition?()
            }
        }
        .padding(12)
        .shadedGlass(cornerRadius: 18, isFocused: false, accent: accent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Piano voicing \(voicing.label), left hand \(lhName)")
        .accessibilityHint("Tap to audition this chord")
    }
}
