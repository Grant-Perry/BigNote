//
//  StudioSettingsView.swift
//  BigNote
//

import SwiftData
import SwiftUI

struct StudioSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Song.createdAt, order: .reverse) private var allSongs: [Song]

    @AppStorage("bignote.preferFlats") private var preferFlats = false
    @AppStorage("bignote.leftHanded") private var isLeftHanded = false
    @AppStorage("bignote.extendedChords") private var extendedChords = true
    @AppStorage(AudioPlaybackEngine.syncOffsetMsKey) private var visualSyncOffsetMs: Double = 0
    @AppStorage(DemoTrackManager.showDemosKey) private var showStudioDemos = false
    @AppStorage(NoteNamingStyle.storageKey) private var noteNamingRaw = NoteNamingStyle.letters.rawValue
    @AppStorage(PianoVoicePreset.storageKey) private var pianoVoiceRaw = PianoVoicePreset.concertGrand.rawValue
    @AppStorage(InstrumentPreferences.storageKey) private var enabledInstrumentsRaw = InstrumentPreferences.defaultRawValue
    @AppStorage(InstrumentPreferences.defaultInstrumentKey) private var defaultInstrumentRaw = InstrumentType.piano.rawValue

    @State private var isUpdatingDemos = false
    @State private var demoStatusMessage: String?

    private let neuralSlots = CoreMLModelRegistry.inspectSlots()

    private var enabledInstruments: [InstrumentType] {
        InstrumentPreferences.enabledInstruments(from: enabledInstrumentsRaw)
    }

    private var installedDemos: [Song] {
        allSongs.filter { $0.sourceType == .studioDemo }
    }

    private var syncOffsetLabel: String {
        let ms = Int(visualSyncOffsetMs.rounded())
        if ms == 0 { return "0 ms (Auto)" }
        return ms > 0 ? "+\(ms) ms" : "\(ms) ms"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                        // Sticky Voicings & Fingering Instrument Toggles Card.
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Label("Voicings & Fingering", systemImage: "pianokeys")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("\(enabledInstruments.count) Active")
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(Color.bigNoteGold)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .shadedGlass(cornerRadius: 9, accent: .bigNoteGold)
                            }

                            Text("Choose which instruments appear in the Voicings & Fingering deck. Settings are saved automatically.")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.65))

                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                                ForEach(InstrumentType.allCases) { inst in
                                    let isOn = InstrumentPreferences.isEnabled(inst, in: enabledInstrumentsRaw)
                                    let isLastEnabled = isOn && enabledInstruments.count == 1
                                    Button {
                                        withAnimation(.snappy(duration: 0.2)) {
                                            enabledInstrumentsRaw = InstrumentPreferences.toggled(inst, in: enabledInstrumentsRaw)
                                            let remaining = InstrumentPreferences.enabledInstruments(from: enabledInstrumentsRaw)
                                            if !remaining.contains(where: { $0.rawValue == defaultInstrumentRaw }),
                                               let first = remaining.first {
                                                defaultInstrumentRaw = first.rawValue
                                            }
                                        }
                                    } label: {
                                        VStack(spacing: 6) {
                                            HStack {
                                                Spacer()
                                                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(isOn ? Color.bigNoteObsidian : .white.opacity(0.35))
                                            }
                                            Image(systemName: inst.systemImage)
                                                .font(.title3.weight(.semibold))
                                            Text(inst.displayName)
                                                .font(.caption.weight(.bold))
                                        }
                                        .padding(10)
                                        .frame(maxWidth: .infinity, minHeight: 78)
                                        .foregroundStyle(isOn ? Color.bigNoteObsidian : .white.opacity(0.75))
                                        .background {
                                            if isOn {
                                                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.bigNoteGold)
                                            }
                                        }
                                        .shadedGlass(cornerRadius: 16, isFocused: isOn, accent: .bigNoteGold)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isLastEnabled)
                                    .opacity(isLastEnabled ? 0.92 : 1.0)
                                    .accessibilityLabel("\(inst.displayName) voicings")
                                    .accessibilityValue(isOn ? "On" : "Off")
                                }
                            }

                            if enabledInstruments.count > 1 {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("DEFAULT INSTRUMENT")
                                        .font(.caption.weight(.heavy))
                                        .foregroundStyle(.white.opacity(0.6))

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            ForEach(enabledInstruments) { inst in
                                                let selected = inst.rawValue == defaultInstrumentRaw
                                                Button {
                                                    defaultInstrumentRaw = inst.rawValue
                                                } label: {
                                                    Label(inst.displayName, systemImage: inst.systemImage)
                                                        .font(.caption.weight(.bold))
                                                        .foregroundStyle(selected ? Color.bigNoteObsidian : .white.opacity(0.85))
                                                        .padding(.horizontal, 12)
                                                        .padding(.vertical, 7)
                                                        .background {
                                                            if selected {
                                                                Capsule().fill(Color.bigNoteCyan)
                                                            }
                                                        }
                                                        .shadedGlass(cornerRadius: 12, isFocused: selected, accent: .bigNoteCyan)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .glassCard(accent: .bigNoteGold, cornerRadius: 24, padding: 18)

                        // Sticky Demo Tracks Toggle & Reset Card.
                        demoTracksCard

                        // Musician Preferences Card.
                        VStack(alignment: .leading, spacing: 14) {
                            Label("Musician Profile", systemImage: "person.crop.circle.fill")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)

                            Toggle(isOn: $preferFlats) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Prefer Flat Spellings (Bb, Eb, Ab)")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Text("Displays flats instead of sharps on chord tiles")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                            }
                            .tint(.bigNoteCyan)
                            .padding(12)
                            .shadedGlass(cornerRadius: 14, accent: .bigNoteCyan)

                            Toggle(isOn: $extendedChords) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Extended 700+ Chord Vocabulary")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                    Text("Detect jazz 9ths, 11ths, 13ths, half-diminished & slash inversions")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                            }
                            .tint(.bigNoteMint)
                            .padding(12)
                            .shadedGlass(cornerRadius: 14, accent: .bigNoteMint)

                            if enabledInstruments.contains(where: \.isFretted) {
                                Toggle(isOn: $isLeftHanded) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Left-Handed Fretboards")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                        Text("Mirrors guitar, ukulele, bass, mandolin & banjo diagrams")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.6))
                                    }
                                }
                                .tint(.bigNoteGold)
                                .padding(12)
                                .shadedGlass(cornerRadius: 14, accent: .bigNoteGold)
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Roll & Score Sync Trim")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.white)
                                        Text("Auto-compensates speaker & Bluetooth latency. Fine-tune if an external receiver drifts.")
                                            .font(.caption)
                                            .foregroundStyle(.white.opacity(0.6))
                                    }
                                    Spacer(minLength: 8)
                                    if abs(visualSyncOffsetMs) >= 1 {
                                        Button("Reset") {
                                            withAnimation(.snappy) { visualSyncOffsetMs = 0 }
                                        }
                                        .font(.caption2.weight(.heavy))
                                        .foregroundStyle(Color.bigNoteCyan)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .shadedGlass(cornerRadius: 8, accent: .bigNoteCyan)
                                        .buttonStyle(.plain)
                                    }
                                }

                                Slider(value: $visualSyncOffsetMs, in: -400...400, step: 25)
                                    .tint(.bigNoteCyan)

                                HStack {
                                    Text("Delay Visuals")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.5))
                                    Spacer()
                                    Text(syncOffsetLabel)
                                        .font(.caption2.monospacedDigit().weight(.heavy))
                                        .foregroundStyle(abs(visualSyncOffsetMs) < 1 ? Color.bigNoteMint : Color.bigNoteGold)
                                    Spacer()
                                    Text("Advance Visuals")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                            }
                            .padding(12)
                            .shadedGlass(cornerRadius: 14, accent: .bigNoteCyan)
                        }
                        .glassCard(accent: .bigNoteViolet, cornerRadius: 24, padding: 18)

                        // Piano Ink Notation & Voice Preferences Card.
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Label("Piano Ink & Sheet Music", systemImage: "music.pages.fill")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.white)
                                InfoCircleButton(topic: .pianoInk)
                                Spacer()
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                Text("SCORE NOTE NOTATION")
                                    .font(.caption.weight(.heavy))
                                    .foregroundStyle(.white.opacity(0.6))

                                HStack(spacing: 8) {
                                    ForEach(NoteNamingStyle.allCases) { style in
                                        let selected = style.rawValue == noteNamingRaw
                                        Button {
                                            noteNamingRaw = style.rawValue
                                        } label: {
                                            Text(style.displayName)
                                                .font(.caption.weight(.bold))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 9)
                                                .foregroundStyle(selected ? Color.bigNoteObsidian : .white.opacity(0.85))
                                                .background {
                                                    if selected {
                                                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.bigNoteCyan)
                                                    }
                                                }
                                                .shadedGlass(cornerRadius: 12, isFocused: selected, accent: .bigNoteCyan)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                Text("DEFAULT PIANO VOICE")
                                    .font(.caption.weight(.heavy))
                                    .foregroundStyle(.white.opacity(0.6))

                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                                    ForEach(PianoVoicePreset.allCases) { voice in
                                        let selected = voice.rawValue == pianoVoiceRaw
                                        Button {
                                            pianoVoiceRaw = voice.rawValue
                                            MidiScoreSynthEngine.shared.preset = voice
                                            MidiScoreSynthEngine.shared.volume = 0.75
                                            MidiScoreSynthEngine.shared.triggerNote(midi: 60, velocity: 90, duration: 0.7)
                                        } label: {
                                            HStack(spacing: 6) {
                                                Image(systemName: voice.systemImage)
                                                    .font(.caption.weight(.bold))
                                                Text(voice.displayName)
                                                    .font(.caption.weight(.bold))
                                                    .lineLimit(1)
                                            }
                                            .frame(maxWidth: .infinity, minHeight: 42)
                                            .foregroundStyle(selected ? Color.bigNoteObsidian : .white.opacity(0.85))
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
                        .glassCard(accent: .bigNoteCyan, cornerRadius: 24, padding: 18)

                        // On-Device AI & Core ML Engine Status Card.
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label("On-Device AI Engines", systemImage: "cpu.fill")
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("100% Offline")
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(Color.bigNoteMint)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .shadedGlass(cornerRadius: 9, accent: .bigNoteMint)
                            }

                            Text("Every engine runs natively on Apple Silicon today. Drop optional Core ML `.mlpackage` weights into BigNote's Models directory to upgrade individual stages.")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.65))

                            ForEach(neuralSlots) { slot in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(slot.name)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(.white)
                                        Spacer()
                                        Text(slot.isCoreMLInstalled ? "Core ML ANE" : "Apple DSP Active")
                                            .font(.caption2.weight(.heavy))
                                            .foregroundStyle(slot.isCoreMLInstalled ? Color.bigNoteGold : Color.bigNoteCyan)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background {
                                                Capsule().fill((slot.isCoreMLInstalled ? Color.bigNoteGold : Color.bigNoteCyan).opacity(0.18))
                                            }
                                    }

                                    Text(slot.role)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.72))

                                    Text("Active backend: \(slot.isCoreMLInstalled ? slot.modelFileName : slot.fallbackDescription)")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                                .padding(12)
                                .shadedGlass(cornerRadius: 14, accent: slot.isCoreMLInstalled ? .bigNoteGold : .bigNoteCyan)
                            }
                        }
                        .glassCard(accent: .bigNoteCyan, cornerRadius: 24, padding: 18)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            // Background rather than a ZStack sibling so the full-bleed scene
            // does not inflate past the safe area and strip bottom footer insets.
            .background {
                BigNoteSceneBackground(accent: .bigNoteViolet, secondaryAccent: .bigNoteCyan)
            }
            .bigNoteAppFooter()
            .navigationTitle("Studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .onChange(of: showStudioDemos) { _, enabled in
                guard !isUpdatingDemos else { return }
                demoStatusMessage = nil
                guard enabled, installedDemos.isEmpty else { return }
                Task {
                    isUpdatingDemos = true
                    await DemoTrackManager.seedDemosIfEmpty(in: modelContext, existingSongs: allSongs)
                    isUpdatingDemos = false
                }
            }
        }
    }

    // MARK: - Demo Tracks Card

    private var demoStatusBadgeText: String {
        if isUpdatingDemos { return "Updating…" }
        guard showStudioDemos else { return "Off" }
        return "\(installedDemos.count) of \(DemoTrackManager.totalDemoCount)"
    }

    private var demoFooterText: String {
        if let demoStatusMessage {
            return demoStatusMessage
        }
        let missing = max(0, DemoTrackManager.totalDemoCount - installedDemos.count)
        if !showStudioDemos {
            return "Demo tracks are hidden. Turn on above or tap Reset Demo Tracks to restore all \(DemoTrackManager.totalDemoCount) sample songs."
        }
        if missing > 0 {
            let noun = missing == 1 ? "demo" : "demos"
            return "\(missing) default \(noun) removed from your Library. Reset to bring back all \(DemoTrackManager.totalDemoCount)."
        }
        return "All \(DemoTrackManager.totalDemoCount) default studio demos are active in your Library."
    }

    private var demoTracksCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Demo Tracks", systemImage: "sparkles")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                Spacer()
                Text(demoStatusBadgeText)
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(showStudioDemos ? Color.bigNoteGold : .white.opacity(0.65))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .shadedGlass(cornerRadius: 9, accent: showStudioDemos ? .bigNoteGold : .bigNoteCyan)
            }

            Toggle(isOn: $showStudioDemos) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show Demo Tracks")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("Off by default. Stays sticky until you change it.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .tint(.bigNoteGold)
            .disabled(isUpdatingDemos)
            .padding(12)
            .shadedGlass(cornerRadius: 14, accent: .bigNoteGold)

            VStack(alignment: .leading, spacing: 10) {
                Text(demoFooterText)
                    .font(.caption)
                    .foregroundStyle(demoStatusMessage != nil ? Color.bigNoteMint : .white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    Task { await resetDemos() }
                } label: {
                    HStack(spacing: 8) {
                        if isUpdatingDemos {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.bigNoteGold)
                        } else {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.bigNoteGold)
                        }
                        Text(isUpdatingDemos ? "Restoring Demos…" : "Reset Demo Tracks")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(DemoTrackManager.totalDemoCount) Songs")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(Color.bigNoteGold.opacity(0.85))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .shadedGlass(
                        cornerRadius: 14,
                        isFocused: showStudioDemos && installedDemos.count < DemoTrackManager.totalDemoCount,
                        accent: .bigNoteGold
                    )
                }
                .buttonStyle(.plain)
                .disabled(isUpdatingDemos)
            }
        }
        .glassCard(accent: .bigNoteAmber, cornerRadius: 24, padding: 18)
    }

    private func resetDemos() async {
        isUpdatingDemos = true
        demoStatusMessage = nil
        await DemoTrackManager.resetDemos(in: modelContext, existingSongs: allSongs)
        showStudioDemos = true
        isUpdatingDemos = false
        withAnimation(.snappy) {
            demoStatusMessage = "Restored all \(DemoTrackManager.totalDemoCount) default demo tracks."
        }
    }
}
