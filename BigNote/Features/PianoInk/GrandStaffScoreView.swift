//
//  GrandStaffScoreView.swift
//  BigNote
//

import SwiftUI

struct GrandStaffScoreView: View {
    let score: QuantizedPianoScore
    let currentTime: Double
    let namingStyle: NoteNamingStyle
    let showChords: Bool
    let showRomanNumerals: Bool
    let showNoteLabels: Bool
    let isIvoryPaper: Bool
    let measuresPerLine: Int
    let staffZoom: CGFloat
    var compactHeight: CGFloat? = nil
    var onTapMeasure: (ScoreMeasure) -> Void

    @State private var autoFollow = true

    private var systems: [[ScoreMeasure]] {
        let perLine = max(2, min(4, measuresPerLine))
        let total = score.measures.count
        guard total > 0 else { return [] }
        return stride(from: 0, to: total, by: perLine).map { start in
            Array(score.measures[start..<min(total, start + perLine)])
        }
    }

    private var activeMeasureNumber: Int {
        score.measures.first(where: { currentTime >= $0.startTime && currentTime < $0.endTime })?.measureNumber
            ?? score.measures.last(where: { currentTime >= $0.startTime })?.measureNumber
            ?? 1
    }

    private var activeSystemIndex: Int {
        let perLine = max(2, min(4, measuresPerLine))
        return max(0, (activeMeasureNumber - 1) / perLine)
    }

    private var paperBackground: Color {
        isIvoryPaper ? Color(red: 0.972, green: 0.960, blue: 0.928) : Color.bigNoteWellTop.opacity(0.95)
    }

    private var inkPrimary: Color {
        isIvoryPaper ? Color(red: 0.11, green: 0.11, blue: 0.13) : .white
    }

    private var staffLineColor: Color {
        isIvoryPaper ? Color.black.opacity(0.32) : Color.white.opacity(0.24)
    }

    private var rhNoteColor: Color {
        isIvoryPaper ? Color(red: 0.08, green: 0.11, blue: 0.18) : .bigNoteCyan
    }

    private var lhNoteColor: Color {
        isIvoryPaper ? Color(red: 0.24, green: 0.18, blue: 0.07) : .bigNoteGold
    }

    private var chordTextColor: Color {
        isIvoryPaper ? Color(red: 0.18, green: 0.24, blue: 0.68) : .bigNoteGold
    }

    private var romanTextColor: Color {
        isIvoryPaper ? Color(red: 0.45, green: 0.22, blue: 0.56) : .bigNoteMint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Compact score meta strip.
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Text(score.keySpec.displayName)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.bigNoteGold)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Text("•")
                        .foregroundStyle(.white.opacity(0.35))
                    Text(score.timeSignatureDisplay)
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Text("•")
                        .foregroundStyle(.white.opacity(0.35))
                    Text("♩\(Int(score.bpm.rounded()))")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(Color.bigNoteCyan)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Spacer()

                Text("Bar \(activeMeasureNumber)/\(score.measureCount)")
                    .font(.caption2.monospacedDigit().weight(.heavy))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .shadedGlass(cornerRadius: 8, accent: .bigNoteCyan)

                Button {
                    autoFollow.toggle()
                } label: {
                    Label(autoFollow ? "Follow" : "Free", systemImage: autoFollow ? "location.fill" : "hand.draw")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(autoFollow ? Color.bigNoteObsidian : .white.opacity(0.85))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background {
                            Capsule().fill(autoFollow ? Color.bigNoteCyan : Color.white.opacity(0.12))
                        }
                }
                .buttonStyle(.plain)
            }

            // Vertically scrollable multi-system Grand Staff sheet.
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 14 * staffZoom) {
                        ForEach(Array(systems.enumerated()), id: \.offset) { sysIdx, sysMeasures in
                            GrandStaffSystemRow(
                                systemIndex: sysIdx,
                                measures: sysMeasures,
                                score: score,
                                currentTime: currentTime,
                                namingStyle: namingStyle,
                                showChords: showChords,
                                showRomanNumerals: showRomanNumerals,
                                showNoteLabels: showNoteLabels,
                                isIvoryPaper: isIvoryPaper,
                                staffZoom: staffZoom,
                                inkPrimary: inkPrimary,
                                staffLineColor: staffLineColor,
                                rhNoteColor: rhNoteColor,
                                lhNoteColor: lhNoteColor,
                                chordTextColor: chordTextColor,
                                romanTextColor: romanTextColor,
                                onTapMeasure: onTapMeasure
                            )
                            .id(sysIdx)
                        }
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 8)
                }
                .frame(height: compactHeight ?? max(300, 340 * staffZoom))
                .background(paperBackground)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isIvoryPaper ? Color.black.opacity(0.18) : Color.white.opacity(0.16), lineWidth: 1)
                }
                .onChange(of: activeSystemIndex) { _, newSys in
                    guard autoFollow else { return }
                    withAnimation(.easeInOut(duration: 0.28)) {
                        proxy.scrollTo(newSys, anchor: .center)
                    }
                }
            }
        }
    }
}

// MARK: - Single Grand Staff System Canvas

private struct GrandStaffSystemRow: View {
    let systemIndex: Int
    let measures: [ScoreMeasure]
    let score: QuantizedPianoScore
    let currentTime: Double
    let namingStyle: NoteNamingStyle
    let showChords: Bool
    let showRomanNumerals: Bool
    let showNoteLabels: Bool
    let isIvoryPaper: Bool
    let staffZoom: CGFloat
    let inkPrimary: Color
    let staffLineColor: Color
    let rhNoteColor: Color
    let lhNoteColor: Color
    let chordTextColor: Color
    let romanTextColor: Color
    var onTapMeasure: (ScoreMeasure) -> Void

    private var lineSpacing: CGFloat { 8.0 * staffZoom }
    private var halfStep: CGFloat { lineSpacing / 2.0 }
    private var staffHeight: CGFloat { lineSpacing * 4 }
    private var staffGap: CGFloat { 46.0 * staffZoom }
    private var topPadding: CGFloat { (showChords ? 44.0 : 24.0) * staffZoom }
    private var bottomPadding: CGFloat { (showRomanNumerals ? 28.0 : 18.0) * staffZoom }
    private var totalHeight: CGFloat { topPadding + staffHeight * 2 + staffGap + bottomPadding }

    var body: some View {
        GeometryReader { geo in
            let headerWidth = computedHeaderWidth()
            let usableWidth = max(60, geo.size.width - headerWidth - 10)
            let measureWidth = usableWidth / CGFloat(max(1, measures.count))

            Canvas { ctx, size in
                let leftX: CGFloat = 14
                let rightX = size.width - 8
                let trebleTopY = topPadding
                let bassTopY = trebleTopY + staffHeight + staffGap

                // 1. Highlight active measure softly.
                for (localIdx, m) in measures.enumerated() {
                    if currentTime >= m.startTime && currentTime < m.endTime {
                        let mx = headerWidth + CGFloat(localIdx) * measureWidth
                        let highlightRect = CGRect(
                            x: mx,
                            y: trebleTopY - 12 * staffZoom,
                            width: measureWidth,
                            height: staffHeight * 2 + staffGap + 24 * staffZoom
                        )
                        ctx.fill(
                            Path(roundedRect: highlightRect, cornerRadius: 6),
                            with: .color(isIvoryPaper ? Color.bigNoteCyan.opacity(0.11) : Color.bigNoteCyan.opacity(0.09))
                        )
                    }
                }

                // 2. Five Treble + Five Bass Staff Lines.
                for i in 0..<5 {
                    let ty = trebleTopY + CGFloat(i) * lineSpacing
                    var tPath = Path()
                    tPath.move(to: CGPoint(x: leftX, y: ty))
                    tPath.addLine(to: CGPoint(x: rightX, y: ty))
                    ctx.stroke(tPath, with: .color(staffLineColor), lineWidth: 0.9)

                    let by = bassTopY + CGFloat(i) * lineSpacing
                    var bPath = Path()
                    bPath.move(to: CGPoint(x: leftX, y: by))
                    bPath.addLine(to: CGPoint(x: rightX, y: by))
                    ctx.stroke(bPath, with: .color(staffLineColor), lineWidth: 0.9)
                }

                // 3. Left Grand Staff Barline & Piano Brace.
                var leftBar = Path()
                leftBar.move(to: CGPoint(x: leftX, y: trebleTopY))
                leftBar.addLine(to: CGPoint(x: leftX, y: bassTopY + staffHeight))
                ctx.stroke(leftBar, with: .color(inkPrimary.opacity(0.85)), lineWidth: 1.8)

                let midY = (trebleTopY + bassTopY + staffHeight) / 2
                var brace = Path()
                brace.move(to: CGPoint(x: leftX - 3, y: trebleTopY))
                brace.addQuadCurve(to: CGPoint(x: leftX - 11, y: midY), control: CGPoint(x: leftX - 12, y: trebleTopY + 18 * staffZoom))
                brace.addQuadCurve(to: CGPoint(x: leftX - 3, y: bassTopY + staffHeight), control: CGPoint(x: leftX - 12, y: bassTopY + staffHeight - 18 * staffZoom))
                ctx.stroke(brace, with: .color(inkPrimary.opacity(0.9)), lineWidth: 2.0)

                // 4. Clefs (Treble & Bass).
                let trebleGlyph = Text("𝄞")
                    .font(.system(size: 34 * staffZoom))
                    .foregroundStyle(inkPrimary)
                ctx.draw(trebleGlyph, at: CGPoint(x: leftX + 14 * staffZoom, y: trebleTopY + staffHeight * 0.45))

                let bassGlyph = Text("𝄢")
                    .font(.system(size: 30 * staffZoom))
                    .foregroundStyle(inkPrimary)
                ctx.draw(bassGlyph, at: CGPoint(x: leftX + 14 * staffZoom, y: bassTopY + staffHeight * 0.48))

                // 5. Key Signature Sharps/Flats.
                var cursorX = leftX + 28 * staffZoom
                let keySymbol = score.keySpec.fifths > 0 ? "♯" : "♭"
                for (i, pos) in score.keySpec.trebleAccidentalPositions.enumerated() {
                    let ay = staffY(position: pos, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: true)
                    let txt = Text(keySymbol).font(.system(size: 13 * staffZoom, weight: .bold)).foregroundStyle(inkPrimary)
                    ctx.draw(txt, at: CGPoint(x: cursorX + CGFloat(i) * 7.5 * staffZoom, y: ay))
                }
                for (i, pos) in score.keySpec.bassAccidentalPositions.enumerated() {
                    let ay = staffY(position: pos, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: false)
                    let txt = Text(keySymbol).font(.system(size: 13 * staffZoom, weight: .bold)).foregroundStyle(inkPrimary)
                    ctx.draw(txt, at: CGPoint(x: cursorX + CGFloat(i) * 7.5 * staffZoom, y: ay))
                }
                cursorX += CGFloat(score.keySpec.accidentalCount) * 7.5 * staffZoom + 5 * staffZoom

                // 6. Time Signature (on first system).
                if systemIndex == 0 {
                    let numText = Text("\(score.timeSignatureNumerator)").font(.system(size: 14 * staffZoom, weight: .heavy, design: .serif)).foregroundStyle(inkPrimary)
                    let denText = Text("\(score.timeSignatureDenominator)").font(.system(size: 14 * staffZoom, weight: .heavy, design: .serif)).foregroundStyle(inkPrimary)
                    ctx.draw(numText, at: CGPoint(x: cursorX + 6 * staffZoom, y: trebleTopY + lineSpacing))
                    ctx.draw(denText, at: CGPoint(x: cursorX + 6 * staffZoom, y: trebleTopY + lineSpacing * 3))
                    ctx.draw(numText, at: CGPoint(x: cursorX + 6 * staffZoom, y: bassTopY + lineSpacing))
                    ctx.draw(denText, at: CGPoint(x: cursorX + 6 * staffZoom, y: bassTopY + lineSpacing * 3))
                }

                // 7. Measures: bar numbers, chords, Roman numerals, Treble & Bass events, barlines, playhead!
                for (localIdx, m) in measures.enumerated() {
                    let mX = headerWidth + CGFloat(localIdx) * measureWidth

                    // Measure number.
                    let barNum = Text("\(m.measureNumber)")
                        .font(.system(size: 9 * staffZoom, weight: .bold, design: .monospaced))
                        .foregroundStyle(inkPrimary.opacity(0.45))
                    ctx.draw(barNum, at: CGPoint(x: mX + 8 * staffZoom, y: trebleTopY - 9 * staffZoom))

                    // Chord symbols & Roman numerals.
                    if showChords || showRomanNumerals {
                        for c in m.chords {
                            let frac = CGFloat(c.beatOffset / max(1.0, m.beatsPerMeasure))
                            let cx = mX + 16 * staffZoom + frac * max(12, measureWidth - 28 * staffZoom)
                            if showChords {
                                let name = c.symbol.displayName(preferFlats: score.keySpec.prefersFlats)
                                let chTxt = Text(name)
                                    .font(.system(size: 11.5 * staffZoom, weight: .heavy, design: .rounded))
                                    .foregroundStyle(chordTextColor)
                                ctx.draw(chTxt, at: CGPoint(x: cx, y: trebleTopY - 30 * staffZoom))
                            }
                            if showRomanNumerals {
                                let rnTxt = Text(c.romanNumeral)
                                    .font(.system(size: 10.5 * staffZoom, weight: .bold, design: .serif))
                                    .foregroundStyle(romanTextColor)
                                ctx.draw(rnTxt, at: CGPoint(x: cx, y: bassTopY + staffHeight + 14 * staffZoom))
                            }
                        }
                    }

                    // Draw Treble & Bass events.
                    drawEvents(
                        m.trebleEvents,
                        in: &ctx,
                        measureX: mX,
                        measureWidth: measureWidth,
                        beatsPerMeasure: m.beatsPerMeasure,
                        trebleTopY: trebleTopY,
                        bassTopY: bassTopY,
                        isTreble: true
                    )
                    drawEvents(
                        m.bassEvents,
                        in: &ctx,
                        measureX: mX,
                        measureWidth: measureWidth,
                        beatsPerMeasure: m.beatsPerMeasure,
                        trebleTopY: trebleTopY,
                        bassTopY: bassTopY,
                        isTreble: false
                    )

                    // Playhead cursor inside active measure (uses the exact same horizontal inset as drawEvents).
                    if currentTime >= m.startTime && currentTime <= m.endTime {
                        let frac = CGFloat((currentTime - m.startTime) / max(0.05, m.endTime - m.startTime))
                        let padLeft: CGFloat = 15 * staffZoom
                        let padRight: CGFloat = 18 * staffZoom
                        let usable = max(16, measureWidth - padLeft - padRight)
                        let px = mX + padLeft + frac * usable
                        var head = Path()
                        head.move(to: CGPoint(x: px, y: trebleTopY - 12 * staffZoom))
                        head.addLine(to: CGPoint(x: px, y: bassTopY + staffHeight + 12 * staffZoom))
                        ctx.stroke(head, with: .color(Color.bigNoteCoral), lineWidth: 2.2)
                    }

                    // Right barline.
                    let barX = mX + measureWidth
                    var barline = Path()
                    barline.move(to: CGPoint(x: barX, y: trebleTopY))
                    barline.addLine(to: CGPoint(x: barX, y: bassTopY + staffHeight))
                    let isFinalMeasure = m.measureNumber == score.measureCount
                    ctx.stroke(barline, with: .color(inkPrimary.opacity(0.75)), lineWidth: isFinalMeasure ? 2.4 : 1.0)
                    if isFinalMeasure {
                        var innerBar = Path()
                        innerBar.move(to: CGPoint(x: barX - 4, y: trebleTopY))
                        innerBar.addLine(to: CGPoint(x: barX - 4, y: bassTopY + staffHeight))
                        ctx.stroke(innerBar, with: .color(inkPrimary.opacity(0.75)), lineWidth: 0.9)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { loc in
                guard loc.x >= headerWidth else {
                    if let first = measures.first { onTapMeasure(first) }
                    return
                }
                let localIdx = max(0, min(measures.count - 1, Int((loc.x - headerWidth) / max(1, measureWidth))))
                onTapMeasure(measures[localIdx])
            }
        }
        .frame(height: totalHeight)
    }

    private func computedHeaderWidth() -> CGFloat {
        let base: CGFloat = 44 * staffZoom
        let keyW = CGFloat(score.keySpec.accidentalCount) * 7.5 * staffZoom
        let timeW: CGFloat = systemIndex == 0 ? 22 * staffZoom : 4 * staffZoom
        return base + keyW + timeW
    }

    private func staffY(position: Int, trebleTopY: CGFloat, bassTopY: CGFloat, isTreble: Bool) -> CGFloat {
        if isTreble {
            return trebleTopY + CGFloat(10 - position) * halfStep
        } else {
            return bassTopY + CGFloat(-2 - position) * halfStep
        }
    }

    private func drawEvents(
        _ events: [ScoreEvent],
        in ctx: inout GraphicsContext,
        measureX: CGFloat,
        measureWidth: CGFloat,
        beatsPerMeasure: Double,
        trebleTopY: CGFloat,
        bassTopY: CGFloat,
        isTreble: Bool
    ) {
        let padLeft: CGFloat = 15 * staffZoom
        let padRight: CGFloat = 18 * staffZoom
        let usable = max(16, measureWidth - padLeft - padRight)

        for ev in events {
            let frac = CGFloat(ev.beatOffset / max(1.0, beatsPerMeasure))
            let x = measureX + padLeft + frac * usable
            let isPlayingNow = currentTime >= ev.startTime - 0.03 && currentTime <= ev.endTime + 0.02

            if ev.isRest {
                let midY = (isTreble ? trebleTopY : bassTopY) + lineSpacing * 2
                let restColor = inkPrimary.opacity(0.62)
                drawVectorRest(
                    value: ev.value,
                    at: CGPoint(x: x, y: midY),
                    lineSpacing: lineSpacing,
                    zoom: staffZoom,
                    color: restColor,
                    in: &ctx
                )
                continue
            }

            let baseColor: Color = isPlayingNow ? .bigNoteCoral : (isTreble ? rhNoteColor : lhNoteColor)
            let ys = ev.notes.map { staffY(position: $0.staffPosition, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: isTreble) }
            let avgPos = ev.notes.map(\.staffPosition).reduce(0, +) / max(1, ev.notes.count)
            let stemUp = isTreble ? (avgPos < 6) : (avgPos < -6)

            for (idx, note) in ev.notes.enumerated() {
                let ny = ys[idx]

                // Ledger lines.
                let minLinePos = isTreble ? 2 : -10
                let maxLinePos = isTreble ? 10 : -2
                if note.staffPosition < minLinePos {
                    var lp = minLinePos - 2
                    while lp >= note.staffPosition {
                        let ly = staffY(position: lp, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: isTreble)
                        var lPath = Path()
                        lPath.move(to: CGPoint(x: x - 7.5 * staffZoom, y: ly))
                        lPath.addLine(to: CGPoint(x: x + 7.5 * staffZoom, y: ly))
                        ctx.stroke(lPath, with: .color(staffLineColor.opacity(1.3)), lineWidth: 1.0)
                        lp -= 2
                    }
                } else if note.staffPosition > maxLinePos {
                    var lp = maxLinePos + 2
                    while lp <= note.staffPosition {
                        let ly = staffY(position: lp, trebleTopY: trebleTopY, bassTopY: bassTopY, isTreble: isTreble)
                        var lPath = Path()
                        lPath.move(to: CGPoint(x: x - 7.5 * staffZoom, y: ly))
                        lPath.addLine(to: CGPoint(x: x + 7.5 * staffZoom, y: ly))
                        ctx.stroke(lPath, with: .color(staffLineColor.opacity(1.3)), lineWidth: 1.0)
                        lp += 2
                    }
                }

                // Accidental.
                if note.accidental != .none {
                    let accTxt = Text(note.accidental.symbol)
                        .font(.system(size: 11.5 * staffZoom, weight: .bold))
                        .foregroundStyle(baseColor)
                    ctx.draw(accTxt, at: CGPoint(x: x - 10 * staffZoom, y: ny))
                }

                // Active note glow halo.
                if isPlayingNow {
                    let glowRect = CGRect(x: x - 8 * staffZoom, y: ny - 6.5 * staffZoom, width: 16 * staffZoom, height: 13 * staffZoom)
                    ctx.fill(Path(ellipseIn: glowRect), with: .color(Color.bigNoteCoral.opacity(0.28)))
                }

                // Notehead oval.
                let headW = 9.2 * staffZoom
                let headH = 6.6 * staffZoom
                let headRect = CGRect(x: x - headW / 2, y: ny - headH / 2, width: headW, height: headH)
                if ev.value.isHollowHead {
                    ctx.fill(Path(ellipseIn: headRect), with: .color(isIvoryPaper ? Color(red: 0.972, green: 0.960, blue: 0.928) : Color.bigNoteObsidian))
                    ctx.stroke(Path(ellipseIn: headRect), with: .color(baseColor), lineWidth: 1.6)
                } else {
                    ctx.fill(Path(ellipseIn: headRect), with: .color(baseColor))
                }

                // Augmentation dot.
                if ev.isDotted {
                    let dotR = 1.8 * staffZoom
                    ctx.fill(Path(ellipseIn: CGRect(x: x + headW / 2 + 2 * staffZoom, y: ny - dotR, width: dotR * 2, height: dotR * 2)), with: .color(baseColor))
                }

                // Optional inline note name label (Letters / German / Do-Re-Mi).
                if showNoteLabels {
                    let lblStr = namingStyle.shortMidiLabel(midi: note.midiPitch, preferFlats: score.keySpec.prefersFlats)
                    let lbl = Text(lblStr)
                        .font(.system(size: 7.5 * staffZoom, weight: .heavy, design: .rounded))
                        .foregroundStyle(isIvoryPaper ? Color.blue.opacity(0.85) : Color.white.opacity(0.88))
                    let offsetY = isTreble ? (-9.5 * staffZoom) : (9.5 * staffZoom)
                    ctx.draw(lbl, at: CGPoint(x: x, y: ny + offsetY))
                }
            }

            // Stem + flags.
            if ev.value.hasStem, let topY = ys.min(), let botY = ys.max() {
                let stemX = stemUp ? (x + 4.1 * staffZoom) : (x - 4.1 * staffZoom)
                let startY = stemUp ? botY : topY
                let endY = stemUp ? (topY - 26 * staffZoom) : (botY + 26 * staffZoom)
                var stem = Path()
                stem.move(to: CGPoint(x: stemX, y: startY))
                stem.addLine(to: CGPoint(x: stemX, y: endY))
                ctx.stroke(stem, with: .color(baseColor), lineWidth: 1.3)

                if ev.value.flagCount > 0 {
                    let dir: CGFloat = stemUp ? 1 : -1
                    for f in 0..<ev.value.flagCount {
                        let fy = stemUp ? (endY + CGFloat(f) * 5.2 * staffZoom) : (endY - CGFloat(f) * 5.2 * staffZoom)
                        var flag = Path()
                        flag.move(to: CGPoint(x: stemX, y: fy))
                        flag.addQuadCurve(
                            to: CGPoint(x: stemX + 7.5 * staffZoom, y: fy + dir * 9 * staffZoom),
                            control: CGPoint(x: stemX + 8.5 * staffZoom, y: fy + dir * 2.5 * staffZoom)
                        )
                        ctx.stroke(flag, with: .color(baseColor), lineWidth: 1.6)
                    }
                }
            }
        }
    }

    /// Vector-drawn engraved rests so no device/font ever renders a missing-glyph `[?]` box.
    private func drawVectorRest(
        value: NoteDurationValue,
        at center: CGPoint,
        lineSpacing: CGFloat,
        zoom: CGFloat,
        color: Color,
        in ctx: inout GraphicsContext
    ) {
        switch value {
        case .whole:
            // Hangs down from the 4th line (one space above center).
            let rect = CGRect(x: center.x - 4.8 * zoom, y: center.y - lineSpacing, width: 9.6 * zoom, height: 3.8 * zoom)
            ctx.fill(Path(rect), with: .color(color))

        case .half:
            // Sits up on the 3rd (middle) line.
            let rect = CGRect(x: center.x - 4.8 * zoom, y: center.y - 3.8 * zoom, width: 9.6 * zoom, height: 3.8 * zoom)
            ctx.fill(Path(rect), with: .color(color))

        case .quarter:
            // Classic engraved quarter rest zigzag + curved hook.
            let s = zoom
            var p = Path()
            p.move(to: CGPoint(x: center.x - 1.5 * s, y: center.y - 10.5 * s))
            p.addLine(to: CGPoint(x: center.x + 3.0 * s, y: center.y - 5.0 * s))
            p.addLine(to: CGPoint(x: center.x - 2.6 * s, y: center.y + 0.2 * s))
            p.addLine(to: CGPoint(x: center.x + 2.8 * s, y: center.y + 5.2 * s))
            p.addQuadCurve(
                to: CGPoint(x: center.x - 1.4 * s, y: center.y + 10.2 * s),
                control: CGPoint(x: center.x - 3.2 * s, y: center.y + 6.5 * s)
            )
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 2.0 * s, lineCap: .round, lineJoin: .round))

        case .eighth, .sixteenth:
            let s = zoom
            let flags = value == .sixteenth ? 2 : 1
            // Slanted stem.
            var stem = Path()
            stem.move(to: CGPoint(x: center.x + 3.0 * s, y: center.y - 6.0 * s))
            stem.addLine(to: CGPoint(x: center.x - 2.2 * s, y: center.y + 8.5 * s))
            ctx.stroke(stem, with: .color(color), style: StrokeStyle(lineWidth: 1.5 * s, lineCap: .round))

            // Flag bulb(s) + curved arm(s).
            for idx in 0..<flags {
                let dy = CGFloat(idx) * 5.2 * s
                let bulbCenter = CGPoint(x: center.x - 2.2 * s + CGFloat(idx) * (-1.0 * s), y: center.y - 4.4 * s + dy)
                let bulbRect = CGRect(x: bulbCenter.x - 2.0 * s, y: bulbCenter.y - 2.0 * s, width: 4.0 * s, height: 4.0 * s)
                ctx.fill(Path(ellipseIn: bulbRect), with: .color(color))

                var arm = Path()
                arm.move(to: bulbCenter)
                arm.addQuadCurve(
                    to: CGPoint(x: center.x + 3.0 * s - CGFloat(idx) * 1.4 * s, y: center.y - 5.6 * s + dy),
                    control: CGPoint(x: center.x + 0.5 * s, y: center.y - 1.5 * s + dy)
                )
                ctx.stroke(arm, with: .color(color), style: StrokeStyle(lineWidth: 1.4 * s, lineCap: .round))
            }
        }
    }
}
