//
//  SyncedLyricsView.swift
//  BigNote
//

import SwiftUI

struct SyncedLyricsView: View {
    let lyrics: [LyricLine]
    let currentTime: Double
    let isTranscribing: Bool
    var onSeek: (Double) -> Void
    var onTranscribe: () -> Void
    var onAddLyric: (Double, String) -> Void

    @State private var showAddSheet = false
    @State private var draftLine = ""

    private var activeLyricID: UUID? {
        lyrics.last(where: { $0.startTime <= currentTime + 0.15 })?.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Label("Synced Lyrics", systemImage: "quote.bubble.fill")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                Spacer()

                ShadedGlassButton(
                    title: "Add Line",
                    systemImage: "plus",
                    accent: .bigNoteGold
                ) {
                    draftLine = ""
                    showAddSheet = true
                }

                ShadedGlassButton(
                    title: isTranscribing ? "Listening…" : "Auto-Detect",
                    systemImage: "waveform",
                    isEnabled: !isTranscribing,
                    accent: .bigNoteCyan,
                    action: onTranscribe
                )
            }

            if lyrics.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "text.quote")
                        .font(.system(size: 34))
                        .foregroundStyle(Color.bigNoteGold.opacity(0.75))
                    Text("No Lyrics Yet")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Run on-device speech recognition to extract karaoke-synced lyrics, or add lines at the current playhead.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.65))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .shadedGlass(cornerRadius: 18, accent: .bigNoteGold)
            } else {
                VStack(spacing: 10) {
                    ForEach(lyrics, id: \.id) { line in
                        let isActive = line.id == activeLyricID
                        Button {
                            onSeek(line.startTime)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Text(formatTime(line.startTime))
                                    .font(.caption.monospacedDigit().weight(.bold))
                                    .foregroundStyle(isActive ? Color.bigNoteGold : .white.opacity(0.45))
                                    .frame(width: 40, alignment: .leading)
                                    .padding(.top, 2)

                                Text(line.text)
                                    .font(isActive ? .title3.weight(.bold) : .body.weight(.medium))
                                    .foregroundStyle(isActive ? .white : .white.opacity(0.62))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(14)
                            .shadedGlass(cornerRadius: 16, isFocused: isActive, accent: .bigNoteGold)
                            .animation(.snappy(duration: 0.2), value: isActive)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .glassCard(accent: .bigNoteGold, cornerRadius: 24, padding: 18)
        .sheet(isPresented: $showAddSheet) {
            NavigationStack {
                ZStack {
                    BigNoteSceneBackground(accent: .bigNoteGold, secondaryAccent: .bigNoteCyan)
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Timestamp: \(formatTime(currentTime))")
                            .font(.caption.monospacedDigit().weight(.bold))
                            .foregroundStyle(Color.bigNoteGold)

                        TextField("Enter lyric line…", text: $draftLine, axis: .vertical)
                            .lineLimit(2...4)
                            .foregroundStyle(.white)
                            .padding(14)
                            .shadedGlass(cornerRadius: 14, isFocused: true, accent: .bigNoteGold)

                        Spacer()
                    }
                    .padding(20)
                }
                .navigationTitle("Add Lyric Line")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showAddSheet = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            let cleaned = draftLine.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !cleaned.isEmpty {
                                onAddLyric(currentTime, cleaned)
                            }
                            showAddSheet = false
                        }
                        .disabled(draftLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private func formatTime(_ sec: Double) -> String {
        let s = max(0, Int(sec.rounded(.down)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
