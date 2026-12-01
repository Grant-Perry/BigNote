//
//  PianoInkStudioView.swift
//  BigNote
//

import SwiftUI

enum PianoInkViewMode: String, CaseIterable, Identifiable {
    case grandStaff = "Score"
    case fallingNotes = "Falling"
    case learn = "Learn"
    case midiRoll = "Roll"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .grandStaff: "music.pages.fill"
        case .fallingNotes: "pianokeys"
        case .learn: "rectangle.split.1x2.fill"
        case .midiRoll: "slider.horizontal.below.rectangle"
        }
    }
}

struct PianoInkStudioView: View {
    let song: Song
    let score: QuantizedPianoScore
    @Bindable var player: AudioPlaybackEngine
    var isLandscape: Bool = false
    var isFullScreen: Bool = false
    var availableHeight: CGFloat = 500
    var onToggleFullScreen: (() -> Void)?
    var onEditScore: () -> Void
    var onExport: () -> Void
    var onTransposeChange: (Int) -> Void

    @AppStorage(NoteNamingStyle.storageKey) private var namingStyleRaw = NoteNamingStyle.letters.rawValue
    @AppStorage("bignote.scoreShowChords") private var showChords = true
    @AppStorage("bignote.scoreShowRoman") private var showRomanNumerals = false
    @AppStorage("bignote.scoreShowNoteLabels") private var showNoteLabels = false
    @AppStorage("bignote.scoreIvoryPaper") private var isIvoryPaper = true
    @AppStorage("bignote.scoreMeasuresPerLine") private var measuresPerLine = 4
    @AppStorage("bignote.scoreZoom") private var staffZoom: Double = 1.0

    @State private var mode: PianoInkViewMode = .grandStaff
    @State private var showDisplayOptions = false

    private var namingStyle: NoteNamingStyle {
        NoteNamingStyle(rawValue: namingStyleRaw) ?? .letters
    }

    var body: some View {
        VStack(spacing: 14) {
            // Optional Synced Video Card for local .mp4 / .mov imports.
            if player.hasVideoTrack, let videoURL = player.loadedMediaURL {
                SyncedVideoPreviewCard(
                    url: videoURL,
                    currentTime: player.currentTime,
                    isPlaying: player.isPlaying,
                    playbackRate: player.playbackRate
                )
            }

            // Main Piano Ink Score / Falling / Learn / Roll Card.
            VStack(alignment: .leading, spacing: 12) {
                headerToolbar

                switch mode {
                case .grandStaff:
                    let barsPerLine: Int = {
                        if isFullScreen { return max(3, measuresPerLine) }
                        if isLandscape { return min(measuresPerLine, 2) }
                        return min(measuresPerLine, 3)
                    }()
                    let sheetHeight: CGFloat? = {
                        if isFullScreen { return max(240, availableHeight - 132) }
                        if isLandscape { return max(220, availableHeight - 156) }
                        return nil
                    }()
                    GrandStaffScoreView(
                        score: score,
                        currentTime: player.currentTime,
                        namingStyle: namingStyle,
                        showChords: showChords,
                        showRomanNumerals: showRomanNumerals,
                        showNoteLabels: showNoteLabels,
                        isIvoryPaper: isIvoryPaper,
                        measuresPerLine: barsPerLine,
                        staffZoom: CGFloat(isLandscape && !isFullScreen ? min(staffZoom, 0.95) : staffZoom),
                        compactHeight: sheetHeight,
                        onTapMeasure: { measure in
                            player.seek(to: measure.startTime)
                            if !player.isPlaying, let firstChord = measure.trebleEvents.first(where: { !$0.isRest }) {
                                for n in firstChord.notes.prefix(4) {
                                    player.auditionPianoNote(midi: n.midiPitch, velocity: n.velocity, duration: 0.7)
                                }
                            }
                        }
                    )

                case .fallingNotes:
                    FallingNotesView(
                        score: score,
                        currentTime: player.currentTime,
                        namingStyle: namingStyle,
                        showChords: showChords,
                        showRomanNumerals: showRomanNumerals,
                        showNoteLabels: showNoteLabels,
                        waterfallHeight: isFullScreen ? max(220, availableHeight - 250) : (isLandscape ? 220 : 250),
                        keyboardHeight: isLandscape ? 82 : 94,
                        onAuditionKey: { midi in
                            player.auditionPianoNote(midi: midi, velocity: 100, duration: 0.85)
                        }
                    )

                case .learn:
                    VStack(spacing: 10) {
                        GrandStaffScoreView(
                            score: score,
                            currentTime: player.currentTime,
                            namingStyle: namingStyle,
                            showChords: showChords,
                            showRomanNumerals: showRomanNumerals,
                            showNoteLabels: showNoteLabels,
                            isIvoryPaper: isIvoryPaper,
                            measuresPerLine: isLandscape ? 4 : 2,
                            staffZoom: CGFloat(max(0.85, min(1.1, staffZoom))),
                            compactHeight: isFullScreen ? max(185, availableHeight * 0.38) : 205,
                            onTapMeasure: { measure in
                                player.seek(to: measure.startTime)
                            }
                        )

                        FallingNotesView(
                            score: score,
                            currentTime: player.currentTime,
                            namingStyle: namingStyle,
                            showChords: showChords,
                            showRomanNumerals: showRomanNumerals,
                            showNoteLabels: showNoteLabels,
                            waterfallHeight: isFullScreen ? max(145, availableHeight * 0.28) : 168,
                            keyboardHeight: 78,
                            onAuditionKey: { midi in
                                player.auditionPianoNote(midi: midi, velocity: 100, duration: 0.8)
                            }
                        )
                    }

                case .midiRoll:
                    PianoRollView(
                        notes: song.sortedMidiNotes,
                        currentTime: player.currentTime,
                        duration: max(score.totalDuration, player.duration),
                        onExportMIDI: onExport,
                        onSeek: { player.seek(to: $0) }
                    )
                }
            }
            .glassCard(accent: .bigNoteCyan, cornerRadius: 24, padding: 14)

            // Balanced Piano Practice, Hand Solo/Mute & Multi-Source Mix Console.
            pianoPracticeAndMixCard
        }
        .popover(isPresented: $showDisplayOptions, arrowEdge: .top) {
            displayOptionsPopover
                .presentationCompactAdaptation(.popover)
        }
    }

    // MARK: - Header Toolbar

    @ViewBuilder
    private var headerToolbar: some View {
        if isLandscape {
            // Single compact toolbar row in landscape so the Grand Staff gets maximum vertical space!
            HStack(spacing: 6) {
                if isFullScreen {
                    Button(player.isPlaying ? "Pause" : "Play", systemImage: player.isPlaying ? "pause.fill" : "play.fill") {
                        player.togglePlayPause()
                    }
                    .labelStyle(.iconOnly)
                    .font(.caption.weight(.black))
                    .foregroundStyle(Color.bigNoteObsidian)
                    .frame(width: 30, height: 28)
                    .background(Capsule().fill(Color.bigNoteCyan))
                    .buttonStyle(.plain)
                }

                InfoCircleButton(topic: .pianoInk)

                modePillsRow

                Button(action: onEditScore) {
                    Image(systemName: "slider.horizontal.2.square")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.bigNoteGold)
                        .frame(width: 30, height: 28)
                        .shadedGlass(cornerRadius: 10, accent: .bigNoteGold)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit Key and Time Signature")

                Button {
                    showDisplayOptions = true
                } label: {
                    Image(systemName: "textformat.size")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 30, height: 28)
                        .shadedGlass(cornerRadius: 10, accent: .bigNoteCyan)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Score Display Options")

                if let onToggleFullScreen {
                    Button(action: onToggleFullScreen) {
                        Image(systemName: isFullScreen ? "sidebar.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isFullScreen ? Color.bigNoteObsidian : .white.opacity(0.9))
                            .frame(width: 30, height: 28)
                            .background {
                                Capsule().fill(isFullScreen ? Color.bigNoteGold : Color.white.opacity(0.14))
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isFullScreen ? "Show Side Panel" : "Expand Score Full Screen")
                }
            }
        } else {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Label("Piano Ink", systemImage: "music.pages.fill")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    InfoCircleButton(topic: .pianoInk)

                    Spacer(minLength: 4)

                    Button(action: onEditScore) {
                        Label("Edit", systemImage: "slider.horizontal.2.square")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.bigNoteGold)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .shadedGlass(cornerRadius: 10, accent: .bigNoteGold)
                    }
                    .buttonStyle(.plain)

                    Button {
                        showDisplayOptions = true
                    } label: {
                        Image(systemName: "textformat.size")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.9))
                            .frame(width: 30, height: 28)
                            .shadedGlass(cornerRadius: 10, accent: .bigNoteCyan)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Score Display Options")
                }

                modePillsRow
            }
        }
    }

    private var modePillsRow: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(PianoInkViewMode.allCases) { item in
                    let selected = item == mode
                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            mode = item
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: item.systemImage)
                                .font(.caption2.weight(.bold))
                            Text(item.rawValue)
                                .font(.caption2.weight(.bold))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .foregroundStyle(selected ? Color.bigNoteObsidian : .white.opacity(0.86))
                        .background {
                            if selected {
                                Capsule().fill(Color.bigNoteCyan)
                            }
                        }
                        .liquidGlassChrome(in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Piano Practice, Hand Separation & Audio Mix Card

    private var pianoPracticeAndMixCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Piano Mix & Practice", systemImage: "pianokeys.inverse")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                Spacer()
                Button(action: onExport) {
                    Label("PDF / XML", systemImage: "square.and.arrow.up")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.bigNoteMint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .shadedGlass(cornerRadius: 10, accent: .bigNoteMint)
                }
                .buttonStyle(.plain)
            }

            // Balanced 2-Column Hand Practice + Speed / Transpose Tiles.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: isLandscape ? 4 : 2), spacing: 10) {
                // Left Hand Toggle Tile
                Button {
                    player.playLeftHand.toggle()
                } label: {
                    VStack(spacing: 4) {
                        HStack {
                            Image(systemName: player.playLeftHand ? "hand.raised.fill" : "hand.raised.slash.fill")
                                .font(.caption.weight(.bold))
                            Spacer()
                            Text(player.playLeftHand ? "ON" : "MUTED")
                                .font(.system(size: 9, weight: .heavy))
                        }
                        Text("Left Hand (LH)")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(player.playLeftHand ? Color.bigNoteObsidian : .white.opacity(0.62))
                    .background {
                        if player.playLeftHand {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bigNoteGold)
                        }
                    }
                    .shadedGlass(cornerRadius: 14, isFocused: player.playLeftHand, accent: .bigNoteGold)
                }
                .buttonStyle(.plain)

                // Right Hand Toggle Tile
                Button {
                    player.playRightHand.toggle()
                } label: {
                    VStack(spacing: 4) {
                        HStack {
                            Image(systemName: player.playRightHand ? "hand.raised.fill" : "hand.raised.slash.fill")
                                .font(.caption.weight(.bold))
                            Spacer()
                            Text(player.playRightHand ? "ON" : "MUTED")
                                .font(.system(size: 9, weight: .heavy))
                        }
                        Text("Right Hand (RH)")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(player.playRightHand ? Color.bigNoteObsidian : .white.opacity(0.62))
                    .background {
                        if player.playRightHand {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bigNoteCyan)
                        }
                    }
                    .shadedGlass(cornerRadius: 14, isFocused: player.playRightHand, accent: .bigNoteCyan)
                }
                .buttonStyle(.plain)

                // Speed Stepper Tile
                VStack(spacing: 5) {
                    HStack {
                        Text("SPEED")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(.white.opacity(0.6))
                        Spacer()
                        Text("\(Int((player.playbackRate * 100).rounded()))%")
                            .font(.caption.monospacedDigit().weight(.black))
                            .foregroundStyle(Color.bigNoteMint)
                    }
                    HStack(spacing: 6) {
                        compactStepBtn("−") {
                            player.playbackRate = max(0.5, (player.playbackRate * 20 - 1).rounded() / 20)
                        }
                        compactStepBtn("1×") {
                            player.playbackRate = 1.0
                        }
                        compactStepBtn("+") {
                            player.playbackRate = min(1.5, (player.playbackRate * 20 + 1).rounded() / 20)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, minHeight: 56)
                .shadedGlass(cornerRadius: 14, accent: .bigNoteMint)

                // Transpose Stepper Tile
                VStack(spacing: 5) {
                    HStack {
                        Text("TRANSPOSE")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(.white.opacity(0.6))
                        Spacer()
                        Text(song.transposeSemitones == 0 ? "Orig" : "\(song.transposeSemitones > 0 ? "+" : "")\(song.transposeSemitones) st")
                            .font(.caption.monospacedDigit().weight(.black))
                            .foregroundStyle(Color.bigNoteViolet)
                    }
                    HStack(spacing: 6) {
                        compactStepBtn("−") {
                            onTransposeChange(max(-6, song.transposeSemitones - 1))
                        }
                        compactStepBtn("0") {
                            onTransposeChange(0)
                        }
                        compactStepBtn("+") {
                            onTransposeChange(min(6, song.transposeSemitones + 1))
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, minHeight: 56)
                .shadedGlass(cornerRadius: 14, accent: .bigNoteViolet)
            }

            // Multi-Source Audio Mix Sliders (Original Audio + Synthesized MIDI Piano).
            VStack(spacing: 10) {
                if player.hasAudioTrack {
                    mixSliderRow(
                        title: "Original Audio",
                        icon: "waveform",
                        value: $player.originalAudioVolume,
                        accent: .bigNoteViolet
                    )
                }

                mixSliderRow(
                    title: "Piano Score Synth",
                    icon: "pianokeys",
                    value: $player.pianoScoreVolume,
                    accent: .bigNoteCyan
                )
            }

            // Selectable Piano Voice Presets (4 balanced tiles).
            VStack(alignment: .leading, spacing: 6) {
                Text("PIANO SOUND")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(.white.opacity(0.55))

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(PianoVoicePreset.allCases) { preset in
                        let selected = player.pianoVoice == preset
                        Button {
                            player.pianoVoice = preset
                            UserDefaults.standard.set(preset.rawValue, forKey: PianoVoicePreset.storageKey)
                            player.auditionPianoNote(midi: 60, velocity: 90, duration: 0.65)
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: preset.systemImage)
                                    .font(.caption.weight(.bold))
                                Text(preset.shortName)
                                    .font(.caption2.weight(.bold))
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(selected ? Color.bigNoteObsidian : .white.opacity(0.84))
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.bigNoteGold)
                                }
                            }
                            .shadedGlass(cornerRadius: 12, isFocused: selected, accent: .bigNoteGold)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .glassCard(accent: .bigNoteGold, cornerRadius: 24, padding: 16)
    }

    // MARK: - Score Display Options Popover

    private var displayOptionsPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Score Display", systemImage: "textformat.size")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                Spacer()
                Button("Done") { showDisplayOptions = false }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.bigNoteCyan)
            }

            // Notation System (Letters / German / Do-Re-Mi)
            VStack(alignment: .leading, spacing: 6) {
                Text("NOTE NAMES")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.white.opacity(0.6))
                HStack(spacing: 6) {
                    ForEach(NoteNamingStyle.allCases) { style in
                        let selected = style.rawValue == namingStyleRaw
                        Button {
                            namingStyleRaw = style.rawValue
                        } label: {
                            Text(style.displayName)
                                .font(.caption2.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .foregroundStyle(selected ? Color.bigNoteObsidian : .white)
                                .background {
                                    if selected { RoundedRectangle(cornerRadius: 10).fill(Color.bigNoteCyan) }
                                }
                                .shadedGlass(cornerRadius: 10, isFocused: selected, accent: .bigNoteCyan)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Measures Per Line
            VStack(alignment: .leading, spacing: 6) {
                Text("MEASURES PER LINE")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.white.opacity(0.6))
                HStack(spacing: 8) {
                    ForEach([2, 3, 4], id: \.self) { count in
                        let selected = measuresPerLine == count
                        Button {
                            measuresPerLine = count
                        } label: {
                            Text("\(count) Bars")
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .foregroundStyle(selected ? Color.bigNoteObsidian : .white)
                                .background {
                                    if selected { RoundedRectangle(cornerRadius: 10).fill(Color.bigNoteGold) }
                                }
                                .shadedGlass(cornerRadius: 10, isFocused: selected, accent: .bigNoteGold)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Staff Zoom
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("STAFF SIZE")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Text("\(Int((staffZoom * 100).rounded()))%")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(Color.bigNoteCyan)
                }
                Slider(value: $staffZoom, in: 0.8...1.35, step: 0.05)
                    .tint(.bigNoteCyan)
            }

            // Toggles
            VStack(spacing: 8) {
                Toggle("Classic Ivory Sheet Paper", isOn: $isIvoryPaper)
                    .tint(.bigNoteGold)
                Toggle("Chord Symbols", isOn: $showChords)
                    .tint(.bigNoteCyan)
                Toggle("Roman Numerals (Degrees)", isOn: $showRomanNumerals)
                    .tint(.bigNoteMint)
                Toggle("Inline Note Labels", isOn: $showNoteLabels)
                    .tint(.bigNoteViolet)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
        }
        .padding(16)
        .frame(width: 296)
        .background(Color.bigNoteSurfaceBottom)
    }

    // MARK: - Helpers

    private func compactStepBtn(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 24)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    private func mixSliderRow(title: String, icon: String, value: Binding<Float>, accent: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(accent)
                .frame(width: 22)

            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.86))
                .frame(width: 108, alignment: .leading)

            Slider(value: value, in: 0...1)
                .tint(accent)

            Text("\(Int((value.wrappedValue * 100).rounded()))%")
                .font(.caption2.monospacedDigit().weight(.bold))
                .foregroundStyle(accent)
                .frame(width: 36, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .shadedGlass(cornerRadius: 12, accent: accent)
    }
}
