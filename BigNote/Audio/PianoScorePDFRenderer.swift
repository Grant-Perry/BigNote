//
//  PianoScorePDFRenderer.swift
//  BigNote
//

import CoreGraphics
import Foundation
import UIKit

nonisolated enum PianoScorePDFRenderer {
    /// Renders a printable two-hand Grand Staff piano sheet music PDF with chords, Roman numerals, key/time signatures, and measures.
    static func renderPDF(
        score: QuantizedPianoScore,
        measuresPerLine: Int = 4,
        showChords: Bool = true,
        showRomanNumerals: Bool = false,
        namingStyle: NoteNamingStyle = .letters
    ) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let marginX: CGFloat = 42
        let contentWidth = pageRect.width - marginX * 2
        let lineSpacing: CGFloat = 6.2
        let halfStep: CGFloat = lineSpacing / 2.0
        let trebleHeight = lineSpacing * 4
        let staffGap: CGFloat = 34
        let grandStaffHeight = trebleHeight * 2 + staffGap
        let systemBlockHeight = grandStaffHeight + 58

        let perLine = max(2, min(4, measuresPerLine))
        let totalMeasures = score.measures.count
        let systems = stride(from: 0, to: totalMeasures, by: perLine).map { start in
            Array(score.measures[start..<min(totalMeasures, start + perLine)])
        }

        return renderer.pdfData { ctx in
            var pageNumber = 1
            var y: CGFloat = 44

            func beginNewPage(isFirst: Bool) {
                ctx.beginPage()
                if isFirst {
                    let titleAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 22, weight: .bold),
                        .foregroundColor: UIColor.black
                    ]
                    let titleSize = NSString(string: score.title).size(withAttributes: titleAttrs)
                    NSString(string: score.title).draw(
                        at: CGPoint(x: (pageRect.width - titleSize.width) / 2, y: 36),
                        withAttributes: titleAttrs
                    )

                    let subText = "\(score.artist)   •   \(score.keySpec.displayName)   •   \(score.timeSignatureDisplay)   •   ♩= \(Int(score.bpm.rounded()))"
                    let subAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 11, weight: .medium),
                        .foregroundColor: UIColor.darkGray
                    ]
                    let subSize = NSString(string: subText).size(withAttributes: subAttrs)
                    NSString(string: subText).draw(
                        at: CGPoint(x: (pageRect.width - subSize.width) / 2, y: 64),
                        withAttributes: subAttrs
                    )
                    y = 104
                } else {
                    let headAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 9.5, weight: .semibold),
                        .foregroundColor: UIColor.gray
                    ]
                    NSString(string: "\(score.title) — Page \(pageNumber)").draw(
                        at: CGPoint(x: marginX, y: 24),
                        withAttributes: headAttrs
                    )
                    y = 54
                }

                // Footer
                let footAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8.5, weight: .regular),
                    .foregroundColor: UIColor.gray
                ]
                NSString(string: "BigNote Piano Ink Score   •   Page \(pageNumber)").draw(
                    at: CGPoint(x: marginX, y: pageRect.height - 28),
                    withAttributes: footAttrs
                )
            }

            beginNewPage(isFirst: true)

            for (sysIdx, systemMeasures) in systems.enumerated() {
                if y + systemBlockHeight > pageRect.height - 40 {
                    pageNumber += 1
                    beginNewPage(isFirst: false)
                }

                let cg = ctx.cgContext
                let trebleTopY = y + 26
                let bassTopY = trebleTopY + trebleHeight + staffGap

                // Draw 5 treble + 5 bass staff lines across the entire system.
                cg.setStrokeColor(UIColor(white: 0.25, alpha: 1.0).cgColor)
                cg.setLineWidth(0.75)
                for line in 0..<5 {
                    let ty = trebleTopY + CGFloat(line) * lineSpacing
                    cg.move(to: CGPoint(x: marginX, y: ty))
                    cg.addLine(to: CGPoint(x: marginX + contentWidth, y: ty))
                    let by = bassTopY + CGFloat(line) * lineSpacing
                    cg.move(to: CGPoint(x: marginX, y: by))
                    cg.addLine(to: CGPoint(x: marginX + contentWidth, y: by))
                }
                cg.strokePath()

                // Left grand staff barline + piano brace bracket.
                cg.setStrokeColor(UIColor.black.cgColor)
                cg.setLineWidth(1.5)
                cg.move(to: CGPoint(x: marginX, y: trebleTopY))
                cg.addLine(to: CGPoint(x: marginX, y: bassTopY + trebleHeight))
                cg.strokePath()

                // Piano brace curve on far left.
                let braceMidY = (trebleTopY + bassTopY + trebleHeight) / 2
                cg.setLineWidth(1.6)
                cg.move(to: CGPoint(x: marginX - 3, y: trebleTopY))
                cg.addQuadCurve(to: CGPoint(x: marginX - 10, y: braceMidY), control: CGPoint(x: marginX - 11, y: trebleTopY + 14))
                cg.addQuadCurve(to: CGPoint(x: marginX - 3, y: bassTopY + trebleHeight), control: CGPoint(x: marginX - 11, y: bassTopY + trebleHeight - 14))
                cg.strokePath()

                // Clefs.
                let clefAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont(name: "AppleSymbols", size: 28) ?? UIFont.systemFont(ofSize: 24),
                    .foregroundColor: UIColor.black
                ]
                NSString(string: "𝄞").draw(at: CGPoint(x: marginX + 4, y: trebleTopY - 6), withAttributes: clefAttrs)
                NSString(string: "𝄢").draw(at: CGPoint(x: marginX + 4, y: bassTopY - 3), withAttributes: clefAttrs)

                // Key signature accidentals.
                let accAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 10, weight: .bold),
                    .foregroundColor: UIColor.black
                ]
                let keySymbol = score.keySpec.fifths > 0 ? "♯" : "♭"
                var headerCursorX = marginX + 26
                for (i, pos) in score.keySpec.trebleAccidentalPositions.enumerated() {
                    let ay = staffY(position: pos, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: true, halfStep: halfStep)
                    NSString(string: keySymbol).draw(at: CGPoint(x: headerCursorX + CGFloat(i) * 6.5, y: ay - 6), withAttributes: accAttrs)
                }
                for (i, pos) in score.keySpec.bassAccidentalPositions.enumerated() {
                    let ay = staffY(position: pos, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: false, halfStep: halfStep)
                    NSString(string: keySymbol).draw(at: CGPoint(x: headerCursorX + CGFloat(i) * 6.5, y: ay - 6), withAttributes: accAttrs)
                }
                headerCursorX += CGFloat(score.keySpec.accidentalCount) * 6.5 + 4

                // Time signature on first system.
                if sysIdx == 0 {
                    let tsAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 12, weight: .heavy),
                        .foregroundColor: UIColor.black
                    ]
                    NSString(string: "\(score.timeSignatureNumerator)").draw(at: CGPoint(x: headerCursorX, y: trebleTopY - 1), withAttributes: tsAttrs)
                    NSString(string: "\(score.timeSignatureDenominator)").draw(at: CGPoint(x: headerCursorX, y: trebleTopY + lineSpacing * 2 - 1), withAttributes: tsAttrs)
                    NSString(string: "\(score.timeSignatureNumerator)").draw(at: CGPoint(x: headerCursorX, y: bassTopY - 1), withAttributes: tsAttrs)
                    NSString(string: "\(score.timeSignatureDenominator)").draw(at: CGPoint(x: headerCursorX, y: bassTopY + lineSpacing * 2 - 1), withAttributes: tsAttrs)
                    headerCursorX += 16
                }

                let notesStartX = headerCursorX + 6
                let usableWidth = (marginX + contentWidth) - notesStartX
                let measureWidth = usableWidth / CGFloat(max(1, systemMeasures.count))

                for (mLocalIdx, measure) in systemMeasures.enumerated() {
                    let mX = notesStartX + CGFloat(mLocalIdx) * measureWidth

                    // Measure number.
                    NSString(string: "\(measure.measureNumber)").draw(
                        at: CGPoint(x: mX + 2, y: trebleTopY - 15),
                        withAttributes: [.font: UIFont.systemFont(ofSize: 7.5, weight: .semibold), .foregroundColor: UIColor.gray]
                    )

                    // Chords & Roman numerals above treble staff.
                    if showChords || showRomanNumerals {
                        for c in measure.chords {
                            let frac = CGFloat(c.beatOffset / max(1.0, measure.beatsPerMeasure))
                            let cx = mX + 6 + frac * (measureWidth - 14)
                            if showChords {
                                let name = c.symbol.displayName(preferFlats: score.keySpec.prefersFlats)
                                NSString(string: name).draw(
                                    at: CGPoint(x: cx, y: trebleTopY - 26),
                                    withAttributes: [.font: UIFont.systemFont(ofSize: 9.5, weight: .bold), .foregroundColor: UIColor.systemIndigo]
                                )
                            }
                            if showRomanNumerals {
                                NSString(string: c.romanNumeral).draw(
                                    at: CGPoint(x: cx, y: bassTopY + trebleHeight + 8),
                                    withAttributes: [.font: UIFont.systemFont(ofSize: 8.5, weight: .semibold), .foregroundColor: UIColor.darkGray]
                                )
                            }
                        }
                    }

                    // Draw Treble & Bass events.
                    drawPDFEvents(
                        measure.trebleEvents,
                        in: cg,
                        measureX: mX,
                        measureWidth: measureWidth,
                        beatsPerMeasure: measure.beatsPerMeasure,
                        trebleTopY: trebleTopY,
                        bassTopY: bassTopY,
                        isTreble: true,
                        halfStep: halfStep,
                        lineSpacing: lineSpacing,
                        namingStyle: namingStyle,
                        preferFlats: score.keySpec.prefersFlats
                    )
                    drawPDFEvents(
                        measure.bassEvents,
                        in: cg,
                        measureX: mX,
                        measureWidth: measureWidth,
                        beatsPerMeasure: measure.beatsPerMeasure,
                        trebleTopY: trebleTopY,
                        bassTopY: bassTopY,
                        isTreble: false,
                        halfStep: halfStep,
                        lineSpacing: lineSpacing,
                        namingStyle: namingStyle,
                        preferFlats: score.keySpec.prefersFlats
                    )

                    // Barline at end of measure.
                    let barX = mX + measureWidth
                    cg.setStrokeColor(UIColor.black.cgColor)
                    cg.setLineWidth(0.9)
                    cg.move(to: CGPoint(x: barX, y: trebleTopY))
                    cg.addLine(to: CGPoint(x: barX, y: bassTopY + trebleHeight))
                    cg.strokePath()
                }

                y += systemBlockHeight
            }
        }
    }

    private static func staffY(
        position: Int,
        trebleTopY: CGFloat,
        bassTopY: CGFloat,
        isTreble: Bool,
        halfStep: CGFloat
    ) -> CGFloat {
        if isTreble {
            // F5 (top treble line) = position +10.
            return trebleTopY + CGFloat(10 - position) * halfStep
        } else {
            // A3 (top bass line) = position -2.
            return bassTopY + CGFloat(-2 - position) * halfStep
        }
    }

    private static func drawPDFEvents(
        _ events: [ScoreEvent],
        in cg: CGContext,
        measureX: CGFloat,
        measureWidth: CGFloat,
        beatsPerMeasure: Double,
        trebleTopY: CGFloat,
        bassTopY: CGFloat,
        isTreble: Bool,
        halfStep: CGFloat,
        lineSpacing: CGFloat,
        namingStyle: NoteNamingStyle,
        preferFlats: Bool
    ) {
        let padX: CGFloat = 10
        let usable = max(20, measureWidth - padX * 2)

        for ev in events {
            let frac = CGFloat(ev.beatOffset / max(1.0, beatsPerMeasure))
            let x = measureX + padX + frac * usable

            if ev.isRest {
                let midY = (isTreble ? trebleTopY : bassTopY) + lineSpacing * 2
                cg.setFillColor(UIColor(white: 0.30, alpha: 1).cgColor)
                cg.setStrokeColor(UIColor(white: 0.30, alpha: 1).cgColor)
                switch ev.value {
                case .whole:
                    cg.fill(CGRect(x: x - 3.5, y: midY - lineSpacing, width: 7, height: 3))
                case .half:
                    cg.fill(CGRect(x: x - 3.5, y: midY - 3, width: 7, height: 3))
                case .quarter:
                    cg.setLineWidth(1.4)
                    cg.setLineCap(.round)
                    cg.setLineJoin(.round)
                    cg.move(to: CGPoint(x: x - 1.2, y: midY - 7.5))
                    cg.addLine(to: CGPoint(x: x + 2.2, y: midY - 3.5))
                    cg.addLine(to: CGPoint(x: x - 2.0, y: midY + 0.2))
                    cg.addLine(to: CGPoint(x: x + 2.0, y: midY + 4.0))
                    cg.addQuadCurve(to: CGPoint(x: x - 1.0, y: midY + 7.5), control: CGPoint(x: x - 2.4, y: midY + 4.8))
                    cg.strokePath()
                case .eighth, .sixteenth:
                    let flags = ev.value == .sixteenth ? 2 : 1
                    cg.setLineWidth(1.1)
                    cg.move(to: CGPoint(x: x + 2.2, y: midY - 4.5))
                    cg.addLine(to: CGPoint(x: x - 1.6, y: midY + 6.5))
                    cg.strokePath()
                    for idx in 0..<flags {
                        let dy = CGFloat(idx) * 3.8
                        let bx = x - 1.8 - CGFloat(idx) * 0.7
                        let by = midY - 3.2 + dy
                        cg.fillEllipse(in: CGRect(x: bx - 1.4, y: by - 1.4, width: 2.8, height: 2.8))
                        cg.move(to: CGPoint(x: bx, y: by))
                        cg.addQuadCurve(to: CGPoint(x: x + 2.2 - CGFloat(idx) * 1.0, y: midY - 4.2 + dy), control: CGPoint(x: x + 0.4, y: midY - 1.0 + dy))
                        cg.strokePath()
                    }
                }
                continue
            }

            let ys = ev.notes.map { staffY(position: $0.staffPosition, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: isTreble, halfStep: halfStep) }
            let avgPos = ev.notes.map(\.staffPosition).reduce(0, +) / max(1, ev.notes.count)
            let stemUp = isTreble ? (avgPos < 6) : (avgPos < -6)

            // Draw noteheads, ledger lines, accidentals.
            for (idx, note) in ev.notes.enumerated() {
                let ny = ys[idx]

                // Ledger lines.
                let minLinePos = isTreble ? 2 : -10
                let maxLinePos = isTreble ? 10 : -2
                cg.setStrokeColor(UIColor(white: 0.25, alpha: 1).cgColor)
                cg.setLineWidth(0.75)
                if note.staffPosition < minLinePos {
                    var lp = minLinePos - 2
                    while lp >= note.staffPosition {
                        let ly = staffY(position: lp, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: isTreble, halfStep: halfStep)
                        cg.move(to: CGPoint(x: x - 6, y: ly))
                        cg.addLine(to: CGPoint(x: x + 6, y: ly))
                        lp -= 2
                    }
                    cg.strokePath()
                } else if note.staffPosition > maxLinePos {
                    var lp = maxLinePos + 2
                    while lp <= note.staffPosition {
                        let ly = staffY(position: lp, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: isTreble, halfStep: halfStep)
                        cg.move(to: CGPoint(x: x - 6, y: ly))
                        cg.addLine(to: CGPoint(x: x + 6, y: ly))
                        lp += 2
                    }
                    cg.strokePath()
                }

                // Accidental.
                if note.accidental != .none {
                    NSString(string: note.accidental.symbol).draw(
                        at: CGPoint(x: x - 10, y: ny - 6),
                        withAttributes: [.font: UIFont.systemFont(ofSize: 9, weight: .bold), .foregroundColor: UIColor.black]
                    )
                }

                // Notehead oval.
                let headRect = CGRect(x: x - 3.6, y: ny - 2.6, width: 7.2, height: 5.2)
                if ev.value.isHollowHead {
                    cg.setFillColor(UIColor.white.cgColor)
                    cg.fillEllipse(in: headRect)
                    cg.setStrokeColor(UIColor.black.cgColor)
                    cg.setLineWidth(1.2)
                    cg.strokeEllipse(in: headRect)
                } else {
                    cg.setFillColor(UIColor.black.cgColor)
                    cg.fillEllipse(in: headRect)
                }

                // Dot.
                if ev.isDotted {
                    cg.setFillColor(UIColor.black.cgColor)
                    cg.fillEllipse(in: CGRect(x: x + 5.2, y: ny - 1.3, width: 2.6, height: 2.6))
                }
            }

            // Stem + flags.
            if ev.value.hasStem, let topY = ys.min(), let botY = ys.max() {
                let stemX = stemUp ? (x + 3.2) : (x - 3.2)
                let startY = stemUp ? botY : topY
                let endY = stemUp ? (topY - 21) : (botY + 21)
                cg.setStrokeColor(UIColor.black.cgColor)
                cg.setLineWidth(1.0)
                cg.move(to: CGPoint(x: stemX, y: startY))
                cg.addLine(to: CGPoint(x: stemX, y: endY))
                cg.strokePath()

                if ev.value.flagCount > 0 {
                    for f in 0..<ev.value.flagCount {
                        let fy = stemUp ? (endY + CGFloat(f) * 4.5) : (endY - CGFloat(f) * 4.5)
                        let dir: CGFloat = stemUp ? 1 : -1
                        cg.move(to: CGPoint(x: stemX, y: fy))
                        cg.addQuadCurve(to: CGPoint(x: stemX + 5.5, y: fy + dir * 7), control: CGPoint(x: stemX + 6, y: fy + dir * 2))
                        cg.strokePath()
                    }
                }
            }
        }
    }
}
