//
//  BigNoteInfoTopics.swift
//  BigNote
//

import SwiftUI

enum BigNoteInfoTopic: String, CaseIterable, Sendable {
    case library
    case chordGrid
    case smartCapo
    case stemMixer
    case midify
    case liveMic
    case onlineBrowse
    case practiceControls
    case instrumentVoicings
    case pianoInk
    case scoreLibrary

    var title: String {
        switch self {
        case .library: "Getting Started"
        case .chordGrid: "Bar-Aligned Chord Grid"
        case .smartCapo: "Smart Capo & Tunings"
        case .stemMixer: "4-Stem Studio Mixer"
        case .midify: "Midify (Audio to MIDI)"
        case .liveMic: "Real-Time Live Mic"
        case .onlineBrowse: "YouTube, SoundCloud & Spotify"
        case .practiceControls: "Speed, Pitch & A/B Loop"
        case .instrumentVoicings: "Voicings & Fingerings"
        case .pianoInk: "Piano Ink Score & Learn"
        case .scoreLibrary: "Open Piano Score Library"
        }
    }

    var icon: String {
        switch self {
        case .library: "music.note.house.fill"
        case .chordGrid: "music.note.list"
        case .smartCapo: "guitars.fill"
        case .stemMixer: "slider.vertical.3"
        case .midify: "pianokeys"
        case .liveMic: "waveform.and.mic"
        case .onlineBrowse: "globe"
        case .practiceControls: "repeat"
        case .instrumentVoicings: "hand.point.up.left.fill"
        case .pianoInk: "music.pages.fill"
        case .scoreLibrary: "book.pages.fill"
        }
    }

    var iconColor: Color {
        switch self {
        case .library: .bigNoteCyan
        case .chordGrid: .bigNoteCyan
        case .smartCapo: .bigNoteGold
        case .stemMixer: .bigNoteViolet
        case .midify: .bigNoteMint
        case .liveMic: .bigNoteCoral
        case .onlineBrowse: .bigNoteAmber
        case .practiceControls: .bigNoteCyan
        case .instrumentVoicings: .bigNoteGold
        case .pianoInk: .bigNoteCyan
        case .scoreLibrary: .bigNoteGold
        }
    }

    var bodyText: String {
        switch self {
        case .library:
            """
            **What it does:** Turns any recording, live instrument, or score into **chords**, **key**, **tempo**, and **playable sheet music**.

            **How to use:** Pick any source in **Start a Song** — tap **Live Mic** to listen right now, **Import File** for audio/MIDI/XML, **YouTube & Web** to capture online tracks, or **Apple Music** for local songs.

            **Tip:** Tap **Manage** on **Recordings** to delete unwanted tracks, or tap the **Recordings** header to collapse the grid. Want built-in sample tracks? Turn on **Demo Tracks** in **Studio**.
            """
        case .chordGrid:
            """
            **What it does:** Organizes detected chords into **bars and beats** synchronized to the track's tempo.

            **How to use:** Tap any tile to jump playback straight to that bar. **Long-press** any chord tile to edit its root, quality, or slash bass.

            **Good to know:** Supports **700+ chord symbols** including jazz extensions, half-diminished, sus, and inversions.
            """
        case .smartCapo:
            """
            **What it does:** Solves for the **easiest capo fret** so awkward flat/sharp keys turn into open guitar or ukulele shapes.

            **How to use:** Tap **Smart Capo** to apply the recommended fret, or dial frets **0–7** manually. Switch tunings (Drop D, DADGAD, Open G) anytime.

            **Tip:** Capo changes chord shapes **without** changing audio pitch—use **Transpose** when you want to shift the song's key.
            """
        case .stemMixer:
            """
            **What it does:** Separates playback into **Vocals**, **Drums**, **Bass**, and **Other** so you can mute parts and play along.

            **How to use:** Drag each fader, or tap **S** (Solo) and **M** (Mute). Export the isolated mix or individual **WAV** stems from the Share menu.

            **Good to know:** Uses instant real-time **DSP stem filtering** out of the box, and automatically upgrades to **HTDemucs Core ML** when local model weights are installed.
            """
        case .midify:
            """
            **What it does:** Converts polyphonic audio into **MIDI notes** displayed on a synced piano roll.

            **How to use:** Preview notes right alongside playback, then export a standard **`.mid`** file for Logic Pro, GarageBand, or Ableton.

            **Tip:** Runs entirely **offline on-device** using spectral harmonic extraction (and supports drop-in **Basic Pitch** Core ML weights).
            """
        case .liveMic:
            """
            **What it does:** Listens to your room, amp, or speakers and identifies chords **in real time**.

            **How to use:** Tap the **Mic orb** to start listening. The outer halo maps live energy across all **12 pitch classes** while your chord history builds below.

            **Good to know:** Tap **Save Session** when you finish jamming to keep the progression in your Library.
            """
        case .onlineBrowse:
            """
            **What it does:** Search **YouTube** or **SoundCloud** right inside BigNote, or paste a **Spotify** share link to match it on YouTube.

            **How to use:** Hit **Play** on the video, tap **Listen & Capture**, and let the song play while BigNote records and transcribes the real audio live. Tap **Finish** when you have the section (or full song) you want.

            **Good to know:** iOS isolates web media streams, so live capture listens through your mic while playback stays on speaker—never fake chords. For direct digital audio, import any local file in **Library**.
            """
        case .practiceControls:
            """
            **What it does:** Slows fast passages down to **50%** without changing pitch, shifts audio pitch **±6 semitones**, and loops tricky sections.

            **How to use:** Tap **Set A** and **Set B** while playing (or snap to bars) to lock a loop. Toggle **Click** for a beat-synced metronome.

            **Tip:** Slow to **75%** while learning a solo, then step up by **5%** each pass.
            """
        case .instrumentVoicings:
            """
            **What it does:** Renders playable fingerings for **Guitar, Piano, Ukulele, Bass, Mandolin, and Banjo**.

            **How to use:** Swipe sideways on the diagram to cycle **alternate voicings** up the neck. Tap the diagram to **audition** how the chord sounds.

            **Good to know:** Flip **Left-Handed** mode in Studio Settings to mirror all fretboards automatically.
            """
        case .pianoInk:
            """
            **What it does:** Turns any recording, MIDI, or MusicXML file into a live **two-hand Grand Staff**, **Falling Notes waterfall**, and split **Learn Mode** — 100% on-device.

            **How to use:** Switch between **Score**, **Falling**, **Learn**, and **Roll**. Tap any measure to jump, mute **LH** or **RH** to practice one hand at a time, and tap **Edit** to fix key or time signatures.

            **Tip:** Blend **Original Audio** with the built-in **Piano Synth** (Grand, Upright, Rhodes, or Felt) and export **PDF Sheet Music**, **MusicXML**, or **MIDI**.
            """
        case .scoreLibrary:
            """
            **What it does:** Gives you curated, openly-licensed **piano repertoire** from Beginner to Advanced with ready-to-play two-hand notation.

            **How to use:** Filter by difficulty and tap any score to open it straight into **Grand Staff**, **Falling Notes**, and **Learn Mode**.

            **Good to know:** Every piece supports **transposition**, **speed control**, **A/B loops**, **hand solo/mute**, and **PDF / MusicXML** export.
            """
        }
    }
}
