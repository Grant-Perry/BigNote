//
//  FretboardDiagramView.swift
//  BigNote
//

import SwiftUI

struct FretboardDiagramView: View {
    let voicing: FretVoicing
    let tuning: InstrumentTuning
    var accent: Color = .bigNoteCyan
    var capoFret: Int = 0
    var isLeftHanded: Bool = false
    var onAudition: (() -> Void)?

    private let visibleFrets = 5

    var body: some View {
        let stringCount = max(4, voicing.frets.count)
        let orderedFrets = isLeftHanded ? Array(voicing.frets.reversed()) : voicing.frets
        let orderedFingers = isLeftHanded ? Array(voicing.fingers.reversed()) : voicing.fingers
        let orderedLabels = isLeftHanded ? Array(tuning.stringLabels.reversed()) : tuning.stringLabels

        VStack(spacing: 6) {
            HStack {
                Text(voicing.positionLabel)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                Spacer()
                if capoFret > 0 {
                    Label("Capo \(capoFret)", systemImage: "pin.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.bigNoteGold)
                }
            }
            .padding(.horizontal, 6)

            Canvas { context, size in
                let leftPad: CGFloat = 28
                let rightPad: CGFloat = 14
                let topPad: CGFloat = 24
                let bottomPad: CGFloat = 22

                let boardRect = CGRect(
                    x: leftPad,
                    y: topPad,
                    width: max(40, size.width - leftPad - rightPad),
                    height: max(60, size.height - topPad - bottomPad)
                )

                let stringSpacing = boardRect.width / CGFloat(max(1, stringCount - 1))
                let fretSpacing = boardRect.height / CGFloat(visibleFrets)

                // Draw frets (horizontal lines).
                for f in 0...visibleFrets {
                    let y = boardRect.minY + CGFloat(f) * fretSpacing
                    var path = Path()
                    path.move(to: CGPoint(x: boardRect.minX, y: y))
                    path.addLine(to: CGPoint(x: boardRect.maxX, y: y))

                    if f == 0 && voicing.baseFret == 1 {
                        let nutColor = capoFret > 0 ? Color.bigNoteGold : Color.white.opacity(0.85)
                        context.stroke(path, with: .color(nutColor), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                    } else {
                        context.stroke(path, with: .color(Color.white.opacity(0.22)), lineWidth: 1.2)
                    }
                }

                // Draw base fret label when up the neck.
                if voicing.baseFret > 1 {
                    let fretText = Text("\(voicing.baseFret)fr")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.bigNoteGold)
                    context.draw(fretText, at: CGPoint(x: 13, y: boardRect.minY + fretSpacing * 0.5))
                }

                // Draw strings (vertical lines, slightly thicker on bass side).
                for s in 0..<stringCount {
                    let x = boardRect.minX + CGFloat(s) * stringSpacing
                    var path = Path()
                    path.move(to: CGPoint(x: x, y: boardRect.minY))
                    path.addLine(to: CGPoint(x: x, y: boardRect.maxY))
                    let gaugeIndex = isLeftHanded ? (stringCount - 1 - s) : s
                    let width = max(1.0, 2.3 - CGFloat(gaugeIndex) * 0.25)
                    context.stroke(path, with: .color(Color.white.opacity(0.45)), lineWidth: width)

                    // String name at bottom.
                    if s < orderedLabels.count {
                        let lbl = Text(orderedLabels[s])
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.55))
                        context.draw(lbl, at: CGPoint(x: x, y: boardRect.maxY + 12))
                    }
                }

                // Draw barre pill if present.
                if let bFret = voicing.barreFret,
                   let fromOrig = voicing.barreFromString,
                   let toOrig = voicing.barreToString {
                    let rel = bFret - voicing.baseFret
                    if rel >= 0 && rel < visibleFrets {
                        let mappedA = isLeftHanded ? (stringCount - 1 - toOrig) : fromOrig
                        let mappedB = isLeftHanded ? (stringCount - 1 - fromOrig) : toOrig
                        let x1 = boardRect.minX + CGFloat(min(mappedA, mappedB)) * stringSpacing - 8
                        let x2 = boardRect.minX + CGFloat(max(mappedA, mappedB)) * stringSpacing + 8
                        let y = boardRect.minY + (CGFloat(rel) + 0.5) * fretSpacing
                        let barreRect = CGRect(x: x1, y: y - 9, width: x2 - x1, height: 18)
                        let pill = Path(roundedRect: barreRect, cornerRadius: 9)
                        context.fill(pill, with: .color(accent.opacity(0.88)))
                    }
                }

                // Draw open/muted markers and fretted finger dots.
                for s in 0..<stringCount {
                    let x = boardRect.minX + CGFloat(s) * stringSpacing
                    let fret = orderedFrets[s]

                    if fret == -1 {
                        let xMark = Text("×")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.white.opacity(0.45))
                        context.draw(xMark, at: CGPoint(x: x, y: boardRect.minY - 12))
                    } else if fret == 0 {
                        let ring = Path(ellipseIn: CGRect(x: x - 5, y: boardRect.minY - 17, width: 10, height: 10))
                        context.stroke(ring, with: .color(accent), lineWidth: 1.8)
                    } else {
                        let rel = fret - voicing.baseFret
                        guard rel >= 0 && rel < visibleFrets else { continue }
                        let y = boardRect.minY + (CGFloat(rel) + 0.5) * fretSpacing
                        let dotRect = CGRect(x: x - 9.5, y: y - 9.5, width: 19, height: 19)
                        context.fill(Path(ellipseIn: dotRect), with: .color(accent))
                        context.stroke(Path(ellipseIn: dotRect), with: .color(Color.white.opacity(0.55)), lineWidth: 1)

                        let finger = s < orderedFingers.count ? orderedFingers[s] : 0
                        if finger > 0 {
                            let fText = Text("\(finger)")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(Color.bigNoteObsidian)
                            context.draw(fText, at: CGPoint(x: x, y: y))
                        }
                    }
                }
            }
            .frame(height: 158)
            .contentShape(Rectangle())
            .onTapGesture {
                onAudition?()
            }
        }
        .padding(12)
        .shadedGlass(cornerRadius: 18, isFocused: false, accent: accent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tuning.instrument.displayName) voicing \(voicing.positionLabel)")
        .accessibilityHint("Tap to audition this chord")
    }
}
