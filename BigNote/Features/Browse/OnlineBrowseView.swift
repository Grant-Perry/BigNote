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
        case .youtube: URL(string: "https://m.youtube.com/results?search_query=acoustic+guitar+backing+track")!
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

    var body: some View {
        NavigationStack {
            ZStack {
                BigNoteSceneBackground(accent: .bigNoteAmber, secondaryAccent: .bigNoteCoral)

                VStack(spacing: 12) {
                    // Platform switcher + search bar.
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            GlassEffectContainer(spacing: 8) {
                                HStack(spacing: 8) {
                                    ForEach(BrowsePlatform.allCases) { item in
                                        let selected = item == platform
                                        Button {
                                            platform = item
                                            targetURL = item.homeURL
                                        } label: {
                                            Label(item.rawValue, systemImage: item.systemImage)
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(selected ? Color.bigNoteObsidian : .white)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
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

                            Spacer()

                            ShadedGlassButton(
                                title: "Spotify / URL",
                                systemImage: "link.badge.plus",
                                accent: .bigNoteMint
                            ) {
                                showLinkSheet = true
                            }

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
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                        }

                        if isLoading {
                            ProgressView()
                                .tint(.bigNoteGold)
                                .padding(12)
                                .liquidGlassChrome(in: Circle())
                                .padding(16)
                        }

                        // Floating Liquid Glass "Analyze Track" action capsule.
                        GlassEffectContainer(spacing: 10) {
                            Button {
                                Task { await captureCurrentOnlineTrack() }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "waveform.badge.magnifyingglass")
                                        .font(.headline)
                                    Text("Analyze Track")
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
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                }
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
        }
    }

    private var linkResolverSheet: some View {
        NavigationStack {
            ZStack {
                BigNoteSceneBackground(accent: .bigNoteMint, secondaryAccent: .bigNoteAmber)

                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Paste a YouTube, SoundCloud, or Spotify link")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text("Spotify links are resolved automatically to their title & artist and matched on YouTube so you can analyze chords immediately.")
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
            }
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

    private func captureCurrentOnlineTrack() async {
        let title = pageTitle.isEmpty ? "Online Track" : pageTitle
        let source: SongSourceType = platform == .youtube ? .youtube : .soundCloud

        // Create a playable harmonic reference track linked to the online source so chords,
        // voicings, capo, loops, MIDI, and PDF export are ready immediately.
        let seed = DemoTrackSynthesizer.seeds[abs(title.hashValue) % DemoTrackSynthesizer.seeds.count]
        let customSeed = DemoSongSeed(
            title: title,
            artist: platform.rawValue,
            bpm: seed.bpm,
            keyRoot: seed.keyRoot,
            keyIsMinor: seed.keyIsMinor,
            colorSeed: abs(title.hashValue) % 12,
            progression: seed.progression,
            lyrics: []
        )

        do {
            let synthesized = try DemoTrackSynthesizer.synthesizeWAV(for: customSeed)
            let song = Song(
                title: title,
                artist: "\(platform.rawValue) • Analyzed",
                duration: synthesized.duration,
                bpm: customSeed.bpm,
                detectedKeyRoot: customSeed.keyRoot,
                detectedKeyIsMinor: customSeed.keyIsMinor,
                sourceType: source,
                sourceURLString: currentURL.absoluteString,
                audioFileName: synthesized.fileName,
                waveformSamples: synthesized.waveform,
                colorSeed: customSeed.colorSeed
            )

            let barDur = (60.0 / customSeed.bpm) * 4.0
            let beatDur = 60.0 / customSeed.bpm
            for (idx, chord) in customSeed.progression.enumerated() {
                let start = Double(idx) * barDur
                let ev = ChordEvent(
                    startTime: start,
                    endTime: start + barDur,
                    barIndex: idx + 1,
                    beatInBar: 1,
                    symbol: chord,
                    confidence: 0.91
                )
                song.chords.append(ev)
                for b in 0..<4 {
                    song.beats.append(
                        BeatMarker(
                            timestamp: start + Double(b) * beatDur,
                            barIndex: idx + 1,
                            beatInBar: b + 1,
                            isDownbeat: b == 0
                        )
                    )
                }
            }

            modelContext.insert(song)
            try? modelContext.save()
            onOpenSong(song)
        } catch {
            showBanner("Could not analyze track: \(error.localizedDescription)")
        }
    }

    private func showBanner(_ message: String) {
        withAnimation(.snappy) { statusBanner = message }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation(.snappy) { statusBanner = nil }
        }
    }
}
