//
//  MidiTrackPickerSheet.swift
//  BigNote
//

import SwiftUI

/// Lets the user pick which tracks from a multi-track Standard MIDI File to read
/// and assign Right Hand (Treble), Left Hand (Bass), or Auto-Split before generating the piano score.
struct MidiTrackPickerSheet: View {
    let parsedFile: ParsedMidiFile
    var onConfirm: ([ExtractedMidiNote]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var enabledTrackIDs: Set<Int>
    @State private var trackHands: [Int: PianoHand]

    init(parsedFile: ParsedMidiFile, onConfirm: @escaping ([ExtractedMidiNote]) -> Void) {
        self.parsedFile = parsedFile
        self.onConfirm = onConfirm
        _enabledTrackIDs = State(initialValue: Set(parsedFile.tracks.map(\.id)))
        var map: [Int: PianoHand] = [:]
        for tr in parsedFile.tracks {
            map[tr.id] = tr.suggestedHand
        }
        _trackHands = State(initialValue: map)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(parsedFile.title)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                        Text("\(parsedFile.tracks.count) MIDI tracks • \(Int(parsedFile.bpm.rounded())) BPM • \(parsedFile.timeSignatureNumerator)/\(parsedFile.timeSignatureDenominator)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .padding(.horizontal, 4)

                    ForEach(parsedFile.tracks) { track in
                        let isEnabled = enabledTrackIDs.contains(track.id)
                        let assignedHand = trackHands[track.id] ?? track.suggestedHand

                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Button {
                                    if isEnabled {
                                        if enabledTrackIDs.count > 1 {
                                            enabledTrackIDs.remove(track.id)
                                        }
                                    } else {
                                        enabledTrackIDs.insert(track.id)
                                    }
                                } label: {
                                    Image(systemName: isEnabled ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(isEnabled ? Color.bigNoteCyan : .white.opacity(0.35))
                                }
                                .buttonStyle(.plain)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                    Text("\(track.noteCount) notes • \(NoteNamingStyle.letters.fullMidiLabel(midi: track.minPitch)) – \(NoteNamingStyle.letters.fullMidiLabel(midi: track.maxPitch))")
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.62))
                                }

                                Spacer()
                            }

                            if isEnabled {
                                HStack(spacing: 8) {
                                    ForEach([PianoHand.right, .left, .auto], id: \.rawValue) { hand in
                                        let active = assignedHand == hand
                                        let tint: Color = hand == .left ? .bigNoteGold : (hand == .right ? .bigNoteCyan : .bigNoteMint)
                                        Button {
                                            trackHands[track.id] = hand
                                        } label: {
                                            Text(hand.shortLabel)
                                                .font(.caption.weight(.bold))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 7)
                                                .foregroundStyle(active ? Color.bigNoteObsidian : .white.opacity(0.82))
                                                .background {
                                                    if active {
                                                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint)
                                                    }
                                                }
                                                .shadedGlass(cornerRadius: 10, isFocused: active, accent: tint)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .glassCard(accent: isEnabled ? .bigNoteCyan : nil, cornerRadius: 20, padding: 14)
                        .opacity(isEnabled ? 1.0 : 0.55)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Select MIDI Tracks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Build Score") {
                        var combined: [ExtractedMidiNote] = []
                        for track in parsedFile.tracks where enabledTrackIDs.contains(track.id) {
                            let chosen = trackHands[track.id] ?? track.suggestedHand
                            for n in track.notes {
                                combined.append(
                                    ExtractedMidiNote(
                                        midiPitch: n.midiPitch,
                                        startTime: n.startTime,
                                        duration: n.duration,
                                        velocity: n.velocity,
                                        handRaw: chosen.rawValue
                                    )
                                )
                            }
                        }
                        combined.sort { $0.startTime < $1.startTime }
                        onConfirm(combined)
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
