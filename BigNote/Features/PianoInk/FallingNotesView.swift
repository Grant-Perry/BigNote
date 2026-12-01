//
//  FallingNotesView.swift
//  BigNote
//

import SwiftUI

struct FallingNotesView: View {
    let score: QuantizedPianoScore
    let currentTime: Double
    let namingStyle: NoteNamingStyle
    let showChords: Bool
    let showRomanNumerals: Bool
    let showNoteLabels: Bool
    var waterfallHeight: CGFloat = 240
    var keyboardHeight: CGFloat = 92
    var onAuditionKey: (Int) -> Void

    /// Lookahead window in seconds (notes fall from top to the strike line at bottom).
    private let lookaheadSeconds: Double = 3.2

    /// Auto-frame keyboard to octave-aligned range around the score's notes (at least C3–C6 = 3 octaves).
    private var keyRange: ClosedRange<Int> {
        let lowOctaveC = max(24, ((min(score.minMidiPitch, 48) - 2) / 12) * 12)
        let highOctaveC = min(96, (((max(score.maxMidiPitch, 76) + 2) / 12) + 1) * 12)
        let span = highOctaveC - lowOctaveC
        if span < 36 {
            return max(24, lowOctaveC)...min(96, lowOctaveC + 36)
        }
        return lowOctaveC...highOctaveC
    }

    private var whiteKeys: [Int] {
        Array(keyRange).filter { !Self.isBlackKey($0) }
    }

    private var activeChordAtPlayhead: ScoreChordAnnotation? {
        for m in score.measures {
            if let match = m.chords.last(where: { $0.startTime <= currentTime + 0.05 }) {
                if currentTime >= m.startTime - 0.05 && currentTime <= m.endTime + 0.1 {
                    return match
                }
            }
        }
        return score.measures.flatMap(\.chords).last(where: { $0.startTime <= currentTime + 0.05 })
    }

    private var activeNotesNow: [Int: PianoHand] {
        var map: [Int: PianoHand] = [:]
        for n in score.playableNotes {
            if currentTime >= n.startTime - 0.02 && currentTime <= n.endTime + 0.02 {
                map[n.midiPitch] = n.hand
            }
        }
        return map
    }

    private static func isBlackKey(_ midi: Int) -> Bool {
        let pc = ((midi % 12) + 12) % 12
        return [1, 3, 6, 8, 10].contains(pc)
    }

    var body: some View {
        let range = keyRange
        let whites = whiteKeys
        let activeMap = activeNotesNow

        VStack(spacing: 0) {
            // Waterfall Canvas + floating Chord Guidance Pill.
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    let whiteW = size.width / CGFloat(max(1, whites.count))
                    let pxPerSec = size.height / CGFloat(lookaheadSeconds)

                    // 1. Subtle lane background (dark lanes for black keys, faint octave lines on C).
                    for (idx, midi) in whites.enumerated() {
                        let x = CGFloat(idx) * whiteW
                        let pc = ((midi % 12) + 12) % 12
                        if pc == 0 {
                            var cLine = Path()
                            cLine.move(to: CGPoint(x: x, y: 0))
                            cLine.addLine(to: CGPoint(x: x, y: size.height))
                            ctx.stroke(
                                cLine,
                                with: .color(midi == 60 ? Color.bigNoteGold.opacity(0.32) : Color.white.opacity(0.10)),
                                lineWidth: midi == 60 ? 1.2 : 0.7
                            )
                        }
                        let nextMidi = midi + 1
                        if nextMidi <= range.upperBound && Self.isBlackKey(nextMidi) {
                            let bx = CGFloat(idx + 1) * whiteW - whiteW * 0.32
                            ctx.fill(
                                Path(CGRect(x: bx, y: 0, width: whiteW * 0.64, height: size.height)),
                                with: .color(Color.black.opacity(0.24))
                            )
                        }
                    }

                    // 2. Horizontal measure grid lines falling down smoothly.
                    for m in score.measures {
                        let dt = m.startTime - currentTime
                        guard dt >= -0.2 && dt <= lookaheadSeconds + 0.2 else { continue }
                        let y = size.height - CGFloat(dt) * pxPerSec
                        var barPath = Path()
                        barPath.move(to: CGPoint(x: 0, y: y))
                        barPath.addLine(to: CGPoint(x: size.width, y: y))
                        ctx.stroke(barPath, with: .color(Color.white.opacity(0.12)), lineWidth: 1.0)

                        let barTxt = Text("Bar \(m.measureNumber)")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.35))
                        ctx.draw(barTxt, at: CGPoint(x: 24, y: y - 8))
                    }

                    // 3. Falling Note Blocks (Cyan = RH, Gold = LH).
                    for note in score.playableNotes {
                        let dtStart = note.startTime - currentTime
                        let dtEnd = note.endTime - currentTime
                        guard dtEnd >= -0.05 && dtStart <= lookaheadSeconds + 0.1 else { continue }
                        guard range.contains(note.midiPitch) else { continue }

                        let rectX = keyRectX(midi: note.midiPitch, whites: whites, whiteWidth: whiteW)
                        let isBlack = Self.isBlackKey(note.midiPitch)
                        let noteW = max(5, isBlack ? (whiteW * 0.60) : (whiteW - 2.5))
                        let bottomY = size.height - CGFloat(dtStart) * pxPerSec
                        let topY = size.height - CGFloat(dtEnd) * pxPerSec
                        let clampedTop = max(-10, topY)
                        let clampedBot = min(size.height + 6, bottomY)
                        let h = max(8, clampedBot - clampedTop)

                        let rect = CGRect(x: rectX - noteW / 2, y: clampedTop, width: noteW, height: h)
                        let isHit = currentTime >= note.startTime - 0.03 && currentTime <= note.endTime + 0.02
                        let handColor: Color = note.hand == .left ? .bigNoteGold : .bigNoteCyan

                        let pill = Path(roundedRect: rect, cornerRadius: min(6, noteW * 0.4))
                        ctx.fill(
                            pill,
                            with: .linearGradient(
                                Gradient(colors: [
                                    isHit ? Color.white : handColor,
                                    handColor.opacity(isHit ? 0.96 : 0.72)
                                ]),
                                startPoint: CGPoint(x: rect.midX, y: rect.maxY),
                                endPoint: CGPoint(x: rect.midX, y: rect.minY)
                            )
                        )
                        ctx.stroke(
                            pill,
                            with: .color(isHit ? Color.white : Color.white.opacity(0.35)),
                            lineWidth: isHit ? 1.4 : 0.7
                        )

                        // Pitch label inside falling block when tall & wide enough.
                        if showNoteLabels && h >= 18 && noteW >= 12 {
                            let lbl = namingStyle.shortMidiLabel(midi: note.midiPitch, preferFlats: score.keySpec.prefersFlats)
                            let txt = Text(lbl)
                                .font(.system(size: min(10, noteW * 0.56), weight: .heavy, design: .rounded))
                                .foregroundStyle(Color.bigNoteObsidian)
                            ctx.draw(txt, at: CGPoint(x: rect.midX, y: min(size.height - 9, rect.maxY - 9)))
                        }
                    }

                    // 4. Glowing Strike Bar at bottom of waterfall.
                    var strike = Path()
                    strike.move(to: CGPoint(x: 0, y: size.height - 1))
                    strike.addLine(to: CGPoint(x: size.width, y: size.height - 1))
                    ctx.stroke(strike, with: .color(Color.white.opacity(0.6)), lineWidth: 2)
                }
                .frame(height: waterfallHeight)
                .background(
                    LinearGradient(
                        colors: [Color.bigNoteObsidian, Color.bigNoteWellTop],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                // Floating Chord + Roman Numeral Guidance Pill & Hand Legend.
                HStack(spacing: 8) {
                    if showChords, let chord = activeChordAtPlayhead {
                        HStack(spacing: 6) {
                            Text(chord.symbol.displayName(preferFlats: score.keySpec.prefersFlats))
                                .font(.subheadline.weight(.black))
                                .foregroundStyle(.white)
                            if showRomanNumerals {
                                Text(chord.romanNumeral)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.bigNoteMint)
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .liquidGlassChrome(in: Capsule(), interactive: false)
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        handDot(color: .bigNoteGold, label: "LH")
                        handDot(color: .bigNoteCyan, label: "RH")
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.5)))
                }
                .padding(10)
            }

            // Interactive Virtual Piano Keyboard.
            GeometryReader { geo in
                let whiteW = geo.size.width / CGFloat(max(1, whites.count))
                let blackW = whiteW * 0.64
                let blackH = geo.size.height * 0.62

                Canvas { ctx, size in
                    // White keys.
                    for (idx, midi) in whites.enumerated() {
                        let rect = CGRect(
                            x: CGFloat(idx) * whiteW + 0.5,
                            y: 0,
                            width: max(2, whiteW - 1.0),
                            height: size.height
                        )
                        let path = Path(roundedRect: rect, cornerRadius: 4)
                        if let hand = activeMap[midi] {
                            let color: Color = hand == .left ? .bigNoteGold : .bigNoteCyan
                            ctx.fill(path, with: .color(color))
                        } else {
                            ctx.fill(path, with: .color(Color.white.opacity(0.93)))
                        }
                        ctx.stroke(path, with: .color(Color.black.opacity(0.35)), lineWidth: 0.7)

                        let pc = ((midi % 12) + 12) % 12
                        if activeMap[midi] != nil || (pc == 0 && whiteW >= 11) {
                            let labelStr = pc == 0 && activeMap[midi] == nil
                                ? "C\((midi / 12) - 1)"
                                : namingStyle.shortMidiLabel(midi: midi, preferFlats: score.keySpec.prefersFlats)
                            let txt = Text(labelStr)
                                .font(.system(size: min(9.5, max(6.5, whiteW * 0.52)), weight: .heavy, design: .rounded))
                                .foregroundStyle(activeMap[midi] != nil ? Color.bigNoteObsidian : Color.black.opacity(0.45))
                            ctx.draw(txt, at: CGPoint(x: rect.midX, y: rect.maxY - 10))
                        }
                    }

                    // Black keys layered cleanly on top.
                    for (idx, midi) in whites.enumerated() {
                        let nextMidi = midi + 1
                        guard nextMidi <= range.upperBound, Self.isBlackKey(nextMidi) else { continue }
                        let x = CGFloat(idx + 1) * whiteW - blackW / 2
                        let rect = CGRect(x: x, y: 0, width: blackW, height: blackH)
                        let path = Path(roundedRect: rect, cornerRadius: 3.5)

                        if let hand = activeMap[nextMidi] {
                            let color: Color = hand == .left ? .bigNoteGold : .bigNoteCyan
                            ctx.fill(path, with: .color(color))
                            ctx.stroke(path, with: .color(.white.opacity(0.9)), lineWidth: 1.0)
                        } else {
                            ctx.fill(path, with: .color(Color(red: 0.08, green: 0.09, blue: 0.14)))
                            ctx.stroke(path, with: .color(.white.opacity(0.16)), lineWidth: 0.6)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { loc in
                    if let tappedMidi = hitTestKeyboard(point: loc, whites: whites, whiteW: whiteW, blackW: blackW, blackH: blackH, upperBound: range.upperBound) {
                        onAuditionKey(tappedMidi)
                    }
                }
            }
            .frame(height: keyboardHeight)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        }
    }

    private func keyRectX(midi: Int, whites: [Int], whiteWidth: CGFloat) -> CGFloat {
        if let idx = whites.firstIndex(of: midi) {
            return (CGFloat(idx) + 0.5) * whiteWidth
        }
        // Black key sits on the right boundary of midi - 1.
        if let prevIdx = whites.firstIndex(of: midi - 1) {
            return CGFloat(prevIdx + 1) * whiteWidth
        }
        return 0
    }

    private func hitTestKeyboard(
        point: CGPoint,
        whites: [Int],
        whiteW: CGFloat,
        blackW: CGFloat,
        blackH: CGFloat,
        upperBound: Int
    ) -> Int? {
        // Check black keys first (they sit on top).
        if point.y <= blackH {
            for (idx, midi) in whites.enumerated() {
                let nextMidi = midi + 1
                guard nextMidi <= upperBound, Self.isBlackKey(nextMidi) else { continue }
                let x = CGFloat(idx + 1) * whiteW - blackW / 2
                if point.x >= x && point.x <= x + blackW {
                    return nextMidi
                }
            }
        }
        // Otherwise hit white key.
        let whiteIdx = Int(point.x / max(1, whiteW))
        guard whiteIdx >= 0 && whiteIdx < whites.count else { return nil }
        return whites[whiteIdx]
    }

    private func handDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.white.opacity(0.86))
        }
    }
}
