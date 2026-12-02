//
//  ScrollingChordPianoRollView.swift
//  BigNote
//

import SwiftUI

nonisolated struct ChordRollSegment: Identifiable, Hashable, Sendable {
    let id: UUID
    let startTime: Double
    let endTime: Double
    let barLabel: String
    let symbol: ChordSymbol
    let bassPitchClass: PitchClass
    let midiNotes: [Int]
}

struct ScrollingChordPianoRollView<LeadingControls: View>: View {
    let segments: [ChordRollSegment]
    let currentTime: Double
    let totalDuration: Double
    let activeSegmentID: UUID?
    let preferFlats: Bool
    var isLiveMode: Bool = false
    var isLandscape: Bool = false
    var isFullScreenRoll: Bool = false
    /// Duration of one bar in seconds (keeps ~2.5–4 bars visible inside the viewport).
    var barDuration: Double = 2.4
    /// Tracked downbeat timestamps so vertical bar lines lock to real audio downbeats instead of drifting.
    var downbeatTimestamps: [Double] = []
    var visibleBars: Double = 3.0
    var rollHeight: CGFloat = 152
    var onToggleFullScreen: (() -> Void)?
    var onTapSegment: (ChordRollSegment) -> Void
    var onLongPressSegment: ((ChordRollSegment) -> Void)?
    @ViewBuilder var leadingHeaderControls: () -> LeadingControls

    @State private var autoFollow = true
    @State private var scrollPosition = ScrollPosition(x: 0)
    @State private var isUserDragging = false

    // Piano roll pitch window: C2 (36) to C5 (72) covers LH bass + RH chords cleanly.
    private let minMidi = 36
    private let maxMidi = 72

    private var windowSeconds: Double {
        max(4.0, barDuration * visibleBars)
    }

    private var chordLaneHeight: CGFloat {
        if isFullScreenRoll { return 88 }
        return isLandscape ? 78 : 64
    }

    private var chordCardHeight: CGFloat {
        chordLaneHeight - 10
    }

    private var topChordFontSize: CGFloat {
        if isFullScreenRoll { return 26 }
        return isLandscape ? 22 : 16
    }

    private var bassChordFontSize: CGFloat {
        if isFullScreenRoll { return 21 }
        return isLandscape ? 18 : 14
    }

    private var minCardWidth: CGFloat {
        if isFullScreenRoll { return 96 }
        return isLandscape ? 82 : 62
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Single-line crisp header bar with optional leading controls, legend, Follow, and Collapse/Expand toggle.
            HStack(spacing: 8) {
                leadingHeaderControls()

                Label("Chord Roll", systemImage: "pianokeys")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)

                Spacer(minLength: 4)

                HStack(spacing: 8) {
                    legendDot(color: .bigNoteCyan, label: "RH")
                    legendDot(color: .bigNoteGold, label: "LH")
                }

                Button {
                    autoFollow.toggle()
                } label: {
                    Label(autoFollow ? "Follow" : "Free", systemImage: autoFollow ? "location.fill" : "hand.draw")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(autoFollow ? Color.bigNoteObsidian : .white.opacity(0.85))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background {
                            Capsule().fill(autoFollow ? Color.bigNoteCyan : Color.white.opacity(0.12))
                        }
                }
                .buttonStyle(.plain)

                if let onToggleFullScreen {
                    Button(action: onToggleFullScreen) {
                        Image(systemName: isFullScreenRoll ? "sidebar.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isFullScreenRoll ? Color.bigNoteObsidian : .white.opacity(0.9))
                            .frame(width: 28, height: 26)
                            .background {
                                Capsule().fill(isFullScreenRoll ? Color.bigNoteGold : Color.white.opacity(0.14))
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isFullScreenRoll ? "Show Side Panel" : "Expand Chord Roll Full Screen")
                }
            }

            // Left piano octave rail + viewport-calibrated horizontally scrollable timeline.
            HStack(spacing: 0) {
                pianoPitchRail
                    .frame(width: 36)

                GeometryReader { viewportGeo in
                    let viewportWidth = max(220, viewportGeo.size.width)
                    let pixelsPerSecond = viewportWidth / CGFloat(windowSeconds)

                    let leadSeconds = windowSeconds * 0.22
                    let contentEndSeconds = max(
                        windowSeconds,
                        totalDuration + (isLiveMode ? leadSeconds : barDuration * 0.5),
                        currentTime + leadSeconds,
                        (segments.last?.endTime ?? 0) + leadSeconds
                    )
                    let timelineWidth = max(viewportWidth, CGFloat(contentEndSeconds) * pixelsPerSecond)

                    ScrollView(.horizontal, showsIndicators: true) {
                        ZStack(alignment: .topLeading) {
                            VStack(alignment: .leading, spacing: 0) {
                                // Top lane: Scrollable chord cards with Top / Bottom (e.g. Bb9 / F) notation.
                                chordNotationLane(
                                    timelineWidth: timelineWidth,
                                    pixelsPerSecond: pixelsPerSecond
                                )
                                .frame(width: timelineWidth, height: chordLaneHeight)

                                Divider()
                                    .overlay(Color.white.opacity(0.16))

                                // Bottom lane: Synced Piano Roll with Gold LH Bass + Cyan RH Notes.
                                pianoRollCanvas(pixelsPerSecond: pixelsPerSecond)
                                    .frame(width: timelineWidth, height: rollHeight)
                            }

                            // Glowing vertical playhead needle (always tracks currentTime).
                            let headX = max(2, min(timelineWidth - 2, CGFloat(currentTime) * pixelsPerSecond))
                            Rectangle()
                                .fill(Color.bigNoteGold)
                                .frame(width: 2.5, height: chordLaneHeight + rollHeight + 1)
                                .shadow(color: Color.bigNoteGold.opacity(0.9), radius: 5)
                                .offset(x: headX)
                                .allowsHitTesting(false)
                        }
                        .frame(width: timelineWidth, height: chordLaneHeight + rollHeight + 1, alignment: .leading)
                    }
                    .scrollPosition($scrollPosition)
                    .onScrollPhaseChange { _, newPhase in
                        switch newPhase {
                        case .interacting:
                            isUserDragging = true
                            if autoFollow {
                                autoFollow = false
                            }
                        case .idle:
                            isUserDragging = false
                        default:
                            break
                        }
                    }
                    .onChange(of: currentTime) { _, newTime in
                        guard autoFollow, !isUserDragging else { return }
                        keepPlayheadInWindow(
                            time: newTime,
                            pixelsPerSecond: pixelsPerSecond,
                            viewportWidth: viewportWidth,
                            timelineWidth: timelineWidth,
                            animated: false
                        )
                    }
                    .onChange(of: segments.count) {
                        guard autoFollow, !isUserDragging else { return }
                        let focusTime = isLiveMode ? max(currentTime, segments.last?.startTime ?? currentTime) : currentTime
                        keepPlayheadInWindow(
                            time: focusTime,
                            pixelsPerSecond: pixelsPerSecond,
                            viewportWidth: viewportWidth,
                            timelineWidth: timelineWidth,
                            animated: true
                        )
                    }
                    .onChange(of: autoFollow) { _, enabled in
                        guard enabled else { return }
                        keepPlayheadInWindow(
                            time: currentTime,
                            pixelsPerSecond: pixelsPerSecond,
                            viewportWidth: viewportWidth,
                            timelineWidth: timelineWidth,
                            animated: true
                        )
                    }
                    .onChange(of: isFullScreenRoll) {
                        guard autoFollow else { return }
                        keepPlayheadInWindow(
                            time: currentTime,
                            pixelsPerSecond: pixelsPerSecond,
                            viewportWidth: viewportWidth,
                            timelineWidth: timelineWidth,
                            animated: false
                        )
                    }
                    .onAppear {
                        keepPlayheadInWindow(
                            time: currentTime,
                            pixelsPerSecond: pixelsPerSecond,
                            viewportWidth: viewportWidth,
                            timelineWidth: timelineWidth,
                            animated: false
                        )
                    }
                }
                .frame(height: chordLaneHeight + rollHeight + 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadedGlass(cornerRadius: 16, accent: .bigNoteCyan)
        }
        .glassCard(accent: .bigNoteCyan, cornerRadius: 24, padding: 14)
    }

    // MARK: - Live Window Tracking

    private func keepPlayheadInWindow(
        time: Double,
        pixelsPerSecond: CGFloat,
        viewportWidth: CGFloat,
        timelineWidth: CGFloat,
        animated: Bool
    ) {
        let headX = CGFloat(time) * pixelsPerSecond
        let anchorRatio: CGFloat = isLiveMode ? 0.78 : 0.36
        let maxScrollX = max(0, timelineWidth - viewportWidth)
        let targetX = max(0, min(maxScrollX, headX - viewportWidth * anchorRatio))

        if animated {
            withAnimation(.easeOut(duration: 0.22)) {
                scrollPosition.scrollTo(x: targetX)
            }
        } else {
            scrollPosition.scrollTo(x: targetX)
        }
    }

    // MARK: - Subviews

    private var pianoPitchRail: some View {
        VStack(spacing: 0) {
            VStack(spacing: 3) {
                Text("TOP")
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(Color.bigNoteCyan)
                Rectangle()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 18, height: 1)
                Text("LH")
                    .font(.system(size: 8.5, weight: .heavy))
                    .foregroundStyle(Color.bigNoteGold)
            }
            .frame(height: chordLaneHeight)
            .frame(maxWidth: .infinity)
            .background(Color.bigNoteObsidian.opacity(0.8))

            Divider().overlay(Color.white.opacity(0.16))

            VStack(spacing: 0) {
                ForEach(["C5", "C4", "C3", "C2"], id: \.self) { label in
                    Text(label)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(label == "C2" || label == "C3" ? Color.bigNoteGold.opacity(0.85) : .white.opacity(0.5))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(height: rollHeight)
            .background(Color.bigNoteObsidian.opacity(0.92))
        }
    }

    private func chordNotationLane(timelineWidth: CGFloat, pixelsPerSecond: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Color.bigNoteWellTop.opacity(0.55)

            Canvas { ctx, size in
                if !downbeatTimestamps.isEmpty {
                    for (idx, ts) in downbeatTimestamps.enumerated() {
                        let x = CGFloat(ts) * pixelsPerSecond
                        guard x >= 0, x < size.width else { continue }
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: 0))
                        line.addLine(to: CGPoint(x: x, y: size.height))
                        ctx.stroke(line, with: .color(Color.white.opacity(0.09)), lineWidth: 1)

                        if segments.isEmpty {
                            let lbl = Text("Bar \(idx + 1)")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.25))
                            ctx.draw(lbl, at: CGPoint(x: x + 22, y: 14))
                        }
                    }
                } else {
                    let barPx = CGFloat(barDuration) * pixelsPerSecond
                    guard barPx > 20 else { return }
                    var x: CGFloat = 0
                    var barNum = 1
                    while x < size.width {
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: 0))
                        line.addLine(to: CGPoint(x: x, y: size.height))
                        ctx.stroke(line, with: .color(Color.white.opacity(0.08)), lineWidth: 1)

                        if segments.isEmpty {
                            let lbl = Text("Bar \(barNum)")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.25))
                            ctx.draw(lbl, at: CGPoint(x: x + 22, y: 14))
                        }
                        x += barPx
                        barNum += 1
                    }
                }
            }

            if segments.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "waveform")
                        .foregroundStyle(Color.bigNoteCyan.opacity(0.6))
                    Text(isLiveMode ? "Play a chord — current bars roll here live…" : "No chord segments")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(.horizontal, 14)
            } else {
                ForEach(Array(segments.enumerated()), id: \.element.id) { idx, seg in
                    let x = CGFloat(seg.startTime) * pixelsPerSecond
                    let rawWidth = CGFloat(max(0.35, seg.endTime - seg.startTime)) * pixelsPerSecond
                    let maxAllowedWidth: CGFloat = {
                        if idx + 1 < segments.count {
                            let nextX = CGFloat(segments[idx + 1].startTime) * pixelsPerSecond
                            return max(38, nextX - x - 4)
                        }
                        return max(minCardWidth, rawWidth - 6)
                    }()
                    let blockWidth = min(maxAllowedWidth, max(minCardWidth, rawWidth - 6))
                    let isActive = seg.id == activeSegmentID
                    let accent = BigNotePalette.accent(forPitchClass: seg.symbol.root.rawValue)
                    let topText = seg.symbol.root.displayName(preferFlats: preferFlats) + seg.symbol.quality.displaySuffix
                    let bottomNote = seg.bassPitchClass.displayName(preferFlats: preferFlats)
                    let isSlash = seg.bassPitchClass != seg.symbol.root

                    VStack(alignment: .leading, spacing: isLandscape ? 3 : 2) {
                        HStack(spacing: 4) {
                            Text(seg.barLabel)
                                .font(.system(size: isLandscape ? 10.5 : 9, weight: .bold, design: .rounded))
                                .foregroundStyle(isActive ? accent : .white.opacity(0.42))
                            Spacer(minLength: 2)
                            if isSlash {
                                Text("INV")
                                    .font(.system(size: 8.5, weight: .heavy))
                                    .foregroundStyle(Color.bigNoteGold)
                            }
                        }

                        // Explicit Top / Bottom slash notation (scaled larger in landscape & full-screen!).
                        HStack(alignment: .firstTextBaseline, spacing: isLandscape ? 4 : 3) {
                            Text(topText)
                                .font(.system(size: topChordFontSize, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)

                            Text("/")
                                .font(.system(size: bassChordFontSize - 1, weight: .bold))
                                .foregroundStyle(Color.bigNoteGold.opacity(isSlash ? 0.95 : 0.45))

                            Text(bottomNote)
                                .font(.system(size: bassChordFontSize, weight: .heavy, design: .rounded))
                                .foregroundStyle(isSlash ? Color.bigNoteGold : Color.bigNoteGold.opacity(0.76))
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, isLandscape ? 11 : 8)
                    .padding(.vertical, isLandscape ? 8 : 6)
                    .frame(width: blockWidth, height: chordCardHeight, alignment: .leading)
                    .shadedGlass(
                        cornerRadius: isLandscape ? 14 : 12,
                        isFocused: isActive,
                        accent: isActive ? accent : (isSlash ? .bigNoteGold : .white),
                        borderWidth: isActive ? 2.0 : 1
                    )
                    .offset(x: x + 3, y: 5)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onTapSegment(seg)
                    }
                    .onLongPressGesture(minimumDuration: 0.35) {
                        onLongPressSegment?(seg)
                    }
                    .accessibilityLabel("\(topText) over \(bottomNote)")
                }
            }
        }
    }

    private func pianoRollCanvas(pixelsPerSecond: CGFloat) -> some View {
        Canvas { ctx, size in
            let pitchSpan = CGFloat(maxMidi - minMidi + 1)
            let rowH = size.height / pitchSpan

            for midi in minMidi...maxMidi {
                let row = CGFloat(maxMidi - midi)
                let y = row * rowH
                let pc = ((midi % 12) + 12) % 12
                let isBlack = [1, 3, 6, 8, 10].contains(pc)

                if isBlack {
                    ctx.fill(
                        Path(CGRect(x: 0, y: y, width: size.width, height: rowH)),
                        with: .color(Color.black.opacity(0.24))
                    )
                }

                if pc == 0 {
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: y + rowH))
                    line.addLine(to: CGPoint(x: size.width, y: y + rowH))
                    let isSplit = (midi == 48)
                    ctx.stroke(
                        line,
                        with: .color(isSplit ? Color.bigNoteGold.opacity(0.32) : Color.white.opacity(0.10)),
                        lineWidth: isSplit ? 1.1 : 0.6
                    )
                }
            }

            if !downbeatTimestamps.isEmpty {
                for ts in downbeatTimestamps {
                    let bx = CGFloat(ts) * pixelsPerSecond
                    guard bx >= 0, bx < size.width else { continue }
                    var barLine = Path()
                    barLine.move(to: CGPoint(x: bx, y: 0))
                    barLine.addLine(to: CGPoint(x: bx, y: size.height))
                    ctx.stroke(barLine, with: .color(Color.white.opacity(0.09)), lineWidth: 0.8)
                }
            } else {
                let barPx = CGFloat(barDuration) * pixelsPerSecond
                if barPx > 20 {
                    var bx: CGFloat = 0
                    while bx < size.width {
                        var barLine = Path()
                        barLine.move(to: CGPoint(x: bx, y: 0))
                        barLine.addLine(to: CGPoint(x: bx, y: size.height))
                        ctx.stroke(barLine, with: .color(Color.white.opacity(0.08)), lineWidth: 0.8)
                        bx += barPx
                    }
                }
            }

            for seg in segments {
                let xStart = CGFloat(seg.startTime) * pixelsPerSecond
                let segW = max(14, CGFloat(max(0.25, seg.endTime - seg.startTime)) * pixelsPerSecond - 4)

                let isActive = seg.id == activeSegmentID
                let chordAccent = BigNotePalette.accent(forPitchClass: seg.symbol.root.rawValue)

                let sortedNotes = seg.midiNotes.sorted()
                let lowestMidi = sortedNotes.first

                for midi in sortedNotes {
                    let clampedMidi = max(minMidi, min(maxMidi, midi))
                    let row = CGFloat(maxMidi - clampedMidi)
                    let y = row * rowH + 0.5
                    let barH = max(6.0, rowH * 1.45)
                    let rect = CGRect(x: xStart + 2, y: y - barH * 0.15, width: segW, height: barH)
                    let isBass = (midi == lowestMidi) || (PitchClass.from(midiNote: midi) == seg.bassPitchClass && midi < 52)
                    let noteColor: Color = isBass ? .bigNoteGold : chordAccent

                    ctx.fill(
                        Path(roundedRect: rect, cornerRadius: barH / 2),
                        with: .color(isActive ? noteColor : noteColor.opacity(0.76))
                    )

                    if isActive {
                        ctx.stroke(
                            Path(roundedRect: rect, cornerRadius: barH / 2),
                            with: .color(Color.white.opacity(0.75)),
                            lineWidth: 0.8
                        )
                    }
                }
            }
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.72))
        }
    }
}

extension ScrollingChordPianoRollView where LeadingControls == EmptyView {
    init(
        segments: [ChordRollSegment],
        currentTime: Double,
        totalDuration: Double,
        activeSegmentID: UUID?,
        preferFlats: Bool,
        isLiveMode: Bool = false,
        isLandscape: Bool = false,
        isFullScreenRoll: Bool = false,
        barDuration: Double = 2.4,
        downbeatTimestamps: [Double] = [],
        visibleBars: Double = 3.0,
        rollHeight: CGFloat = 152,
        onToggleFullScreen: (() -> Void)? = nil,
        onTapSegment: @escaping (ChordRollSegment) -> Void,
        onLongPressSegment: ((ChordRollSegment) -> Void)? = nil
    ) {
        self.segments = segments
        self.currentTime = currentTime
        self.totalDuration = totalDuration
        self.activeSegmentID = activeSegmentID
        self.preferFlats = preferFlats
        self.isLiveMode = isLiveMode
        self.isLandscape = isLandscape
        self.isFullScreenRoll = isFullScreenRoll
        self.barDuration = barDuration
        self.downbeatTimestamps = downbeatTimestamps
        self.visibleBars = visibleBars
        self.rollHeight = rollHeight
        self.onToggleFullScreen = onToggleFullScreen
        self.onTapSegment = onTapSegment
        self.onLongPressSegment = onLongPressSegment
        self.leadingHeaderControls = { EmptyView() }
    }
}
