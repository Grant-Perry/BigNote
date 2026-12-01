//
//  ExportService.swift
//  BigNote
//

import AVFoundation
import Foundation
import UIKit

nonisolated struct ExportSongSnapshot: Sendable {
    let title: String
    let artist: String
    let keyDisplay: String
    let bpm: Double
    let capo: Int
    let transpose: Int
    let chords: [(bar: Int, symbol: String)]
    let lyrics: [(time: String, text: String)]
    let midiNotes: [ExtractedMidiNote]
    let audioURL: URL?
}

nonisolated enum ExportService {
    /// Generates a clean printable PDF chord sheet and returns its temporary file URL.
    static func exportPDF(for snapshot: ExportSongSnapshot) throws -> URL {
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            var y: CGFloat = 46
            let left: CGFloat = 44
            let width = pageRect.width - left * 2

            // Title & metadata header.
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 24, weight: .bold),
                .foregroundColor: UIColor.label
            ]
            NSString(string: snapshot.title).draw(at: CGPoint(x: left, y: y), withAttributes: titleAttrs)
            y += 32

            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 13, weight: .medium),
                .foregroundColor: UIColor.secondaryLabel
            ]
            let meta = "\(snapshot.artist)   •   Key: \(snapshot.keyDisplay)   •   \(Int(snapshot.bpm.rounded())) BPM   •   Capo: \(snapshot.capo)"
            NSString(string: meta).draw(at: CGPoint(x: left, y: y), withAttributes: subAttrs)
            y += 28

            // Divider line.
            let dividerPath = UIBezierPath()
            dividerPath.move(to: CGPoint(x: left, y: y))
            dividerPath.addLine(to: CGPoint(x: left + width, y: y))
            UIColor.separator.setStroke()
            dividerPath.lineWidth = 1
            dividerPath.stroke()
            y += 20

            // Section header: Chord Progression.
            let sectionAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14, weight: .bold),
                .foregroundColor: UIColor.systemIndigo
            ]
            NSString(string: "CHORD PROGRESSION").draw(at: CGPoint(x: left, y: y), withAttributes: sectionAttrs)
            y += 24

            // 4-column bar grid.
            let cols = 4
            let cellW = (width - CGFloat(cols - 1) * 10) / CGFloat(cols)
            let cellH: CGFloat = 44
            let chordFont = UIFont.systemFont(ofSize: 16, weight: .bold)
            let barFont = UIFont.systemFont(ofSize: 10, weight: .semibold)

            for (idx, item) in snapshot.chords.enumerated() {
                let col = idx % cols
                let x = left + CGFloat(col) * (cellW + 10)
                if col == 0 && idx > 0 {
                    y += cellH + 10
                }
                if y + cellH > pageRect.height - 60 {
                    ctx.beginPage()
                    y = 46
                }

                let rect = CGRect(x: x, y: y, width: cellW, height: cellH)
                let box = UIBezierPath(roundedRect: rect, cornerRadius: 8)
                UIColor.systemGray6.setFill()
                box.fill()
                UIColor.systemGray4.setStroke()
                box.lineWidth = 0.75
                box.stroke()

                NSString(string: "BAR \(item.bar)").draw(
                    at: CGPoint(x: x + 8, y: y + 5),
                    withAttributes: [.font: barFont, .foregroundColor: UIColor.secondaryLabel]
                )
                NSString(string: item.symbol).draw(
                    at: CGPoint(x: x + 8, y: y + 19),
                    withAttributes: [.font: chordFont, .foregroundColor: UIColor.label]
                )
            }

            y += cellH + 30

            // Optional synced lyrics section.
            if !snapshot.lyrics.isEmpty {
                if y > pageRect.height - 120 {
                    ctx.beginPage()
                    y = 46
                }
                NSString(string: "LYRICS").draw(at: CGPoint(x: left, y: y), withAttributes: sectionAttrs)
                y += 22

                let lyricAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 12, weight: .regular),
                    .foregroundColor: UIColor.label
                ]
                for line in snapshot.lyrics {
                    if y > pageRect.height - 50 {
                        ctx.beginPage()
                        y = 46
                    }
                    NSString(string: "[\(line.time)]  \(line.text)").draw(
                        at: CGPoint(x: left, y: y),
                        withAttributes: lyricAttrs
                    )
                    y += 20
                }
            }

            // Footer.
            let footer = "Generated with BigNote"
            NSString(string: footer).draw(
                at: CGPoint(x: left, y: pageRect.height - 34),
                withAttributes: [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.tertiaryLabel]
            )
        }

        let safeName = sanitizedFilename(snapshot.title)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName)-Chords.pdf")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Exports a printable two-hand Grand Staff Piano Sheet Music PDF (.pdf).
    static func exportPianoScorePDF(
        for score: QuantizedPianoScore,
        measuresPerLine: Int = 4,
        showChords: Bool = true,
        showRomanNumerals: Bool = false,
        namingStyle: NoteNamingStyle = .letters
    ) throws -> URL {
        let data = PianoScorePDFRenderer.renderPDF(
            score: score,
            measuresPerLine: measuresPerLine,
            showChords: showChords,
            showRomanNumerals: showRomanNumerals,
            namingStyle: namingStyle
        )
        let safeName = sanitizedFilename(score.title)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName)-PianoScore.pdf")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Exports a two-staff MusicXML 4.0 score (.musicxml) ready for MuseScore, Sibelius, Dorico & Piano Ink.
    static func exportMusicXML(for score: QuantizedPianoScore) throws -> URL {
        let data = MusicXMLWriter.makeMusicXMLData(for: score)
        let safeName = sanitizedFilename(score.title)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName).musicxml")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Exports polyphonic extracted notes to a valid Standard MIDI File (.mid).
    static func exportMIDI(for snapshot: ExportSongSnapshot) throws -> URL {
        let data = MidiFileWriter.makeMidiData(
            notes: snapshot.midiNotes,
            bpm: snapshot.bpm,
            trackName: snapshot.title
        )
        let safeName = sanitizedFilename(snapshot.title)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName).mid")
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Renders audio with current speed, pitch transposition, and stem EQ mix to a fresh WAV file.
    static func exportWAV(
        sourceURL: URL,
        title: String,
        rate: Float,
        pitchSemitones: Int,
        stemMixer: StemMixerState
    ) throws -> URL {
        let sourceFile = try AVAudioFile(forReading: sourceURL)
        let format = sourceFile.processingFormat

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let timePitch = AVAudioUnitTimePitch()
        let eq = AVAudioUnitEQ(numberOfBands: 4)

        timePitch.rate = rate
        timePitch.pitch = Float(pitchSemitones * 100)

        eq.bands[0].filterType = .lowShelf
        eq.bands[0].frequency = 175
        eq.bands[0].gain = max(-26, min(6, (stemMixer.effectiveGain(for: .bass) - 1) * 24))
        eq.bands[0].bypass = false

        eq.bands[1].filterType = .parametric
        eq.bands[1].frequency = 480
        eq.bands[1].bandwidth = 1.4
        eq.bands[1].gain = max(-26, min(6, (stemMixer.effectiveGain(for: .other) - 1) * 24))
        eq.bands[1].bypass = false

        eq.bands[2].filterType = .parametric
        eq.bands[2].frequency = 2100
        eq.bands[2].bandwidth = 1.3
        eq.bands[2].gain = max(-26, min(6, (stemMixer.effectiveGain(for: .vocals) - 1) * 24))
        eq.bands[2].bypass = false

        eq.bands[3].filterType = .highShelf
        eq.bands[3].frequency = 6200
        eq.bands[3].gain = max(-26, min(6, (stemMixer.effectiveGain(for: .drums) - 1) * 24))
        eq.bands[3].bypass = false

        engine.attach(player)
        engine.attach(timePitch)
        engine.attach(eq)
        engine.connect(player, to: timePitch, format: format)
        engine.connect(timePitch, to: eq, format: format)
        engine.connect(eq, to: engine.mainMixerNode, format: format)

        let maxFrames: AVAudioFrameCount = 4096
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: maxFrames)
        try engine.start()

        player.scheduleFile(sourceFile, at: nil)
        player.play()

        let safeName = sanitizedFilename(title)
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName)-Mix.wav")
        if FileManager.default.fileExists(atPath: outURL.path) {
            try? FileManager.default.removeItem(at: outURL)
        }

        let outputFile = try AVAudioFile(forWriting: outURL, settings: format.settings)
        guard let renderBuffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: maxFrames) else {
            throw AudioAnalysisError.unreadableTrack
        }

        let expectedOutputFrames = AVAudioFramePosition(Double(sourceFile.length) / Double(max(0.25, rate)))
        while engine.manualRenderingSampleTime < expectedOutputFrames {
            let framesToRender = min(maxFrames, AVAudioFrameCount(expectedOutputFrames - engine.manualRenderingSampleTime))
            let status = try engine.renderOffline(framesToRender, to: renderBuffer)
            switch status {
            case .success:
                try outputFile.write(from: renderBuffer)
            case .insufficientDataFromInputNode:
                break
            case .cannotDoInCurrentContext:
                continue
            case .error:
                throw AudioAnalysisError.unreadableTrack
            @unknown default:
                break
            }
        }

        player.stop()
        engine.stop()
        return outURL
    }

    private static func sanitizedFilename(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = raw
            .replacingOccurrences(of: " ", with: "-")
            .unicodeScalars
            .filter { allowed.contains($0) }
        let str = String(String.UnicodeScalarView(cleaned))
        return str.isEmpty ? "BigNote-Export" : str
    }
}
