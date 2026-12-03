//
//  OnlineBrowseView.swift
//  BigNote
//

import SwiftData
import SwiftUI

enum BrowsePlatform: String, CaseIterable, Identifiable {
    case youtube = "YouTube"
    case soundCloud = "SoundCloud"

    var id: String { rawValue }

    var homeURL: URL {
        switch self {
        case .youtube: URL(string: "https://m.youtube.com/results?search_query=sweet+home+alabama")!
        case .soundCloud: URL(string: "https://m.soundcloud.com/discover")!
        }
    }

    var systemImage: String {
        switch self {
        case .youtube: "play.rectangle.fill"
        case .soundCloud: "cloud.fill"
        }
    }
}

struct OnlineBrowseView: View {
    @Environment(\.modelContext) private var modelContext
    @AppStorage("bignote.preferFlats") private var preferFlats = false
    @AppStorage("bignote.extendedChords") private var extendedChords = true
    var onOpenSong: (Song) -> Void

    @State private var platform: BrowsePlatform = .youtube
    @State private var targetURL: URL = BrowsePlatform.youtube.homeURL
    @State private var currentURL: URL = BrowsePlatform.youtube.homeURL
    @State private var pageTitle: String = "YouTube"
    @State private var isLoading = false

    @State private var searchText = ""
    @State private var showLinkSheet = false
    @State private var pastedLink = ""
    @State private var isResolvingLink = false
    @State private var statusBanner: String?

    // Real live audio capture while YouTube / SoundCloud plays on screen!
    @State private var captureEngine = LiveMicEngine()
    @State private var isAnalyzingCapture = false
    @State private var analysisProgress: Double = 0
    @State private var analysisStage = ""

    private let analyzer = AudioFileAnalyzer()

    var body: some View {
        NavigationStack {
            ZStack {
                BigNoteSceneBackground(accent: .bigNoteAmber, secondaryAccent: .bigNoteCoral)

                VStack(spacing: 10) {
                    // Platform switcher + search bar.
                    VStack(spacing: 10) {
                        HStack(spacing: 6) {
                            GlassEffectContainer(spacing: 6) {
                                HStack(spacing: 6) {
                                    ForEach(BrowsePlatform.allCases) { item in
                                        let selected = item == platform
                                        Button {
                                            platform = item
                                            targetURL = item.homeURL
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: item.systemImage)
                                                    .font(.caption2.weight(.bold))
                                                Text(item.rawValue)
                                                    .font(.caption.weight(.bold))
                                                    .lineLimit(1)
                                            }
                                            .fixedSize(horizontal: true, vertical: false)
                                            .foregroundStyle(selected ? Color.bigNoteObsidian : .white)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 7)
                                            .background {
                                                if selected {
                                                    Capsule().fill(Color.bigNoteGold)
                                                }
                                            }
                                            .liquidGlassChrome(in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            Spacer(minLength: 2)

                            Button {
                                showLinkSheet = true
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "link.badge.plus")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(Color.bigNoteMint)
                                    Text("Spotify / URL")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.white.opacity(0.94))
                                        .lineLimit(1)
                                }
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .shadedGlass(cornerRadius: 12, isFocused: false, accent: .bigNoteMint)
                            }
                            .buttonStyle(.plain)

                            InfoCircleButton(topic: .onlineBrowse)
                        }

                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(.white.opacity(0.6))
                            TextField("Search songs, artists, or paste link…", text: $searchText)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .foregroundStyle(.white)
                                .submitLabel(.search)
                                .onSubmit(runSearch)

                            if !searchText.isEmpty {
                                Button("Clear", systemImage: "xmark.circle.fill") {
                                    searchText = ""
                                }
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.white.opacity(0.55))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .shadedGlass(cornerRadius: 14, accent: .bigNoteAmber)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)

                    // Embedded WebView inside sculptural glass frame.
                    ZStack(alignment: .bottomTrailing) {
                        WebPlayerView(
                            url: targetURL,
                            currentURL: $currentURL,
                            pageTitle: $pageTitle,
                            isLoading: $isLoading
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(
                                    captureEngine.isListening ? Color.bigNoteCoral.opacity(0.65) : Color.white.opacity(0.14),
                                    lineWidth: captureEngine.isListening ? 1.8 : 1
                                )
                        }

                        if isLoading {
                            ProgressView()
                                .tint(.bigNoteGold)
                                .padding(12)
                                .liquidGlassChrome(in: Circle())
                                .padding(16)
                        }

                        // Floating "Listen & Capture" button when idle (keeps YouTube playing!).
                        if !captureEngine.isListening && !isAnalyzingCapture {
                            GlassEffectContainer(spacing: 10) {
                                Button {
                                    Task { await startLiveOnlineCapture() }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "waveform.badge.magnifyingglass")
                                            .font(.headline)
                                        Text("Listen & Capture")
                                            .font(.subheadline.weight(.bold))
                                    }
                                    .foregroundStyle(Color.bigNoteObsidian)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 12)
                                    .background(Capsule().fill(Color.bigNoteGold))
                                    .liquidGlassChrome(in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(16)
                        }
                    }
                    .padding(.horizontal, 14)

                    // Live Capture Studio HUD docked cleanly below WebView while YouTube keeps playing!
                    if captureEngine.isListening {
                        liveCaptureHUD
                            .padding(.horizontal, 14)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.bottom, 12)
                .animation(.snappy(duration: 0.25), value: captureEngine.isListening)
            }
            .navigationTitle("Browse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .sheet(isPresented: $showLinkSheet) {
                linkResolverSheet
            }
            .overlay(alignment: .top) {
                if let statusBanner {
                    Text(statusBanner)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .liquidGlassChrome(in: Capsule())
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .overlay {
                if isAnalyzingCapture {
                    ZStack {
                        Color.black.opacity(0.6).ignoresSafeArea()
                        VStack(spacing: 12) {
                            ProgressView(value: analysisProgress)
                                .tint(.bigNoteGold)
                                .frame(width: 230)
                            Text(analysisStage.isEmpty ? "Analyzing captured audio…" : analysisStage)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                            Text("\(Int((analysisProgress * 100).rounded()))%")
                                .font(.caption.monospacedDigit().weight(.heavy))
                                .foregroundStyle(Color.bigNoteGold)
                        }
                        .padding(22)
                        .glassCard(accent: .bigNoteGold, cornerRadius: 22, padding: 8)
                    }
                }
            }
            .onDisappear {
                if captureEngine.isListening {
                    captureEngine.stop()
                    captureEngine.discardUnsavedRecording()
                }
            }
        }
    }

    // MARK: - Live Capture HUD (stays visible while YouTube plays!)

    private var liveCaptureHUD: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                // Pulsing live indicator + timer.
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.bigNoteCoral)
                        .frame(width: 9, height: 9)
                    Text("LISTENING • \(formatElapsed(captureEngine.elapsedSeconds))")
                        .font(.caption2.monospacedDigit().weight(.heavy))
                        .foregroundStyle(Color.bigNoteCoral)
                }

                Spacer()

                // Live audio input level meter.
                HStack(spacing: 2) {
                    ForEach(0..<8, id: \.self) { idx in
                        let lit = Float(idx) / 8.0 < captureEngine.inputLevel
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(lit ? Color.bigNoteMint : Color.white.opacity(0.16))
                            .frame(width: 3, height: CGFloat(6.0 + Double(idx) * 1.4))
                    }
                }

                Text("\(captureEngine.chordHistory.count) chords")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white.opacity(0.75))
            }

            HStack(spacing: 12) {
                // Live detected chord readout.
                VStack(alignment: .leading, spacing: 2) {
                    if let chord = captureEngine.currentChord {
                        let top = chord.root.displayName(preferFlats: preferFlats) + chord.quality.displaySuffix
                        let bass = (captureEngine.currentBassPitchClass ?? chord.effectiveBass).displayName(preferFlats: preferFlats)
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(top)
                                .font(.title2.weight(.black))
                                .foregroundStyle(.white)
                            Text("/ \(bass)")
                                .font(.headline.weight(.heavy))
                                .foregroundStyle(Color.bigNoteGold)
                        }
                    } else {
                        Text(captureEngine.inputLevel < 0.04 ? "Keep speaker on & play video…" : "Listening to track…")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                    }

                    Text("Let the song play, then tap Finish to save real audio & full transcription.")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.58))
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                HStack(spacing: 8) {
                    Button {
                        captureEngine.stop()
                        captureEngine.discardUnsavedRecording()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(width: 38, height: 38)
                            .shadedGlass(cornerRadius: 12, accent: .bigNoteCoral)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel Capture")

                    Button {
                        Task { await finishAndAnalyzeOnlineCapture() }
                    } label: {
                        Label("Finish", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.bigNoteObsidian)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.bigNoteGold))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .glassCard(accent: .bigNoteCoral, cornerRadius: 22, padding: 14)
    }

    // MARK: - Link Resolver Sheet

    private var linkResolverSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Paste a YouTube, SoundCloud, or Spotify link")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Spotify links are resolved automatically to their title & artist and matched on YouTube so you can play and capture chords in real time.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))

                    TextField("https://open.spotify.com/track/…", text: $pastedLink)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .foregroundStyle(.white)
                        .padding(14)
                        .shadedGlass(cornerRadius: 14, isFocused: !pastedLink.isEmpty, accent: .bigNoteMint)
                }
                .glassCard(accent: .bigNoteMint)

                Button {
                    Task { await resolvePastedLink() }
                } label: {
                    HStack {
                        if isResolvingLink {
                            ProgressView().tint(Color.bigNoteObsidian)
                        } else {
                            Image(systemName: "sparkles")
                        }
                        Text(isResolvingLink ? "Resolving Link…" : "Resolve & Open")
                            .font(.headline.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(Color.bigNoteObsidian)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.bigNoteMint))
                }
                .buttonStyle(.plain)
                .disabled(pastedLink.trimmingCharacters(in: .whitespaces).isEmpty || isResolvingLink)

                Spacer()
            }
            .padding(20)
            .navigationTitle("Match Online Link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showLinkSheet = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Search & Link Actions

    private func runSearch() {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }

        if q.lowercased().hasPrefix("http://") || q.lowercased().hasPrefix("https://") {
            pastedLink = q
            Task { await resolvePastedLink() }
            return
        }

        let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        switch platform {
        case .youtube:
            if let url = URL(string: "https://m.youtube.com/results?search_query=\(encoded)") {
                targetURL = url
            }
        case .soundCloud:
            if let url = URL(string: "https://m.soundcloud.com/search?q=\(encoded)") {
                targetURL = url
            }
        }
    }

    private func resolvePastedLink() async {
        isResolvingLink = true
        defer { isResolvingLink = false }
        do {
            let resolved = try await LinkResolverService.resolve(urlString: pastedLink)
            showLinkSheet = false
            if let ytSearch = resolved.youtubeSearchURL {
                platform = .youtube
                targetURL = ytSearch
                showBanner("Matched \"\(resolved.title)\" on YouTube")
            } else {
                platform = resolved.sourceType == .soundCloud ? .soundCloud : .youtube
                targetURL = resolved.canonicalURL
                showBanner("Opened \"\(resolved.title)\"")
            }
            pastedLink = ""
        } catch {
            showBanner(error.localizedDescription)
        }
    }

    // MARK: - Real Audio Capture & Analysis of Playing YouTube / SoundCloud Track

    private func startLiveOnlineCapture() async {
        captureEngine.extendedVocabulary = extendedChords
        await captureEngine.start(allowMixingWithPlayback: true)
        if let err = captureEngine.errorMessage {
            showBanner(err)
        } else {
            showBanner("Listening live — press Play on the video and tap Finish when done")
        }
    }

    private func finishAndAnalyzeOnlineCapture() async {
        let elapsed = captureEngine.elapsedSeconds
        guard elapsed >= 1.2 else {
            showBanner("Let the track play for at least a few seconds before finishing.")
            return
        }

        isAnalyzingCapture = true
        analysisProgress = 0.05
        analysisStage = "Saving captured audio…"
        defer { isAnalyzingCapture = false }

        guard let recordedFileName = captureEngine.finalizeRecordingFileName() else {
            showBanner("No audio was captured. Make sure speaker volume is up and try again.")
            return
        }

        let wavURL = SongAudioStorage.fileURL(for: recordedFileName)
        let cleanTitle = pageTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "\(platform.rawValue) Capture"
            : pageTitle
        let source: SongSourceType = platform == .youtube ? .youtube : .soundCloud

        do {
            let result = try await analyzer.analyze(
                url: wavURL,
                extendedChords: extendedChords
            ) { progress, stage in
                Task { @MainActor in
                    self.analysisProgress = progress
                    self.analysisStage = stage
                }
            }

            let song = Song(
                title: cleanTitle,
                artist: "\(platform.rawValue) • Live Capture",
                duration: result.duration,
                bpm: result.bpm,
                timeSignatureNumerator: result.timeSignatureNumerator,
                detectedKeyRoot: result.keyRoot,
                detectedKeyIsMinor: result.keyIsMinor,
                sourceType: source,
                sourceURLString: currentURL.absoluteString,
                audioFileName: recordedFileName,
                waveformSamples: result.waveformSamples,
                colorSeed: result.keyRoot.rawValue
            )

            for c in result.chords {
                song.chords.append(
                    ChordEvent(
                        startTime: c.startTime,
                        endTime: c.endTime,
                        barIndex: c.barIndex,
                        beatInBar: c.beatInBar,
                        symbol: c.symbol,
                        confidence: c.confidence
                    )
                )
            }
            for b in result.beats {
                song.beats.append(
                    BeatMarker(
                        timestamp: b.timestamp,
                        barIndex: b.barIndex,
                        beatInBar: b.beatInBar,
                        isDownbeat: b.isDownbeat
                    )
                )
            }
            for n in result.midiNotes {
                song.midiNotes.append(
                    MidiNoteEvent(
                        midiPitch: n.midiPitch,
                        startTime: n.startTime,
                        duration: n.duration,
                        velocity: n.velocity,
                        handRaw: n.handRaw
                    )
                )
            }

            modelContext.insert(song)
            try modelContext.save()
            onOpenSong(song)
        } catch {
            try? FileManager.default.removeItem(at: wavURL)
            showBanner("Could not analyze captured audio: \(error.localizedDescription)")
        }
    }

    private func formatElapsed(_ sec: Double) -> String {
        let s = max(0, Int(sec.rounded(.down)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func showBanner(_ message: String) {
        withAnimation(.snappy) { statusBanner = message }
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            withAnimation(.snappy) { statusBanner = nil }
        }
    }
}
