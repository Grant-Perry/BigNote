//
//  CoreMLModelRegistry.swift
//  BigNote
//

import CoreML
import Foundation

nonisolated struct NeuralEngineSlot: Identifiable, Sendable, Hashable {
    let id: String
    let name: String
    let role: String
    let modelFileName: String
    let fallbackDescription: String
    let isCoreMLInstalled: Bool
}

nonisolated enum CoreMLModelRegistry {
    static var modelsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("BigNoteModels", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func isModelAvailable(named baseName: String) -> Bool {
        if Bundle.main.url(forResource: baseName, withExtension: "mlmodelc") != nil {
            return true
        }
        let compiled = modelsDirectory.appendingPathComponent("\(baseName).mlmodelc")
        let package = modelsDirectory.appendingPathComponent("\(baseName).mlpackage")
        return FileManager.default.fileExists(atPath: compiled.path)
            || FileManager.default.fileExists(atPath: package.path)
    }

    static func inspectSlots() -> [NeuralEngineSlot] {
        [
            NeuralEngineSlot(
                id: "chords",
                name: "Chord Transformer",
                role: "700+ chord & voicing recognition",
                modelFileName: "BigNoteChordNet",
                fallbackDescription: "Accelerate vDSP Chromagram + Harmonic Templates",
                isCoreMLInstalled: isModelAvailable(named: "BigNoteChordNet")
            ),
            NeuralEngineSlot(
                id: "beats",
                name: "Beat This!",
                role: "Downbeat, bar & BPM tracking",
                modelFileName: "BigNoteBeatThis",
                fallbackDescription: "vDSP Spectral Flux + Autocorrelation Tracker",
                isCoreMLInstalled: isModelAvailable(named: "BigNoteBeatThis")
            ),
            NeuralEngineSlot(
                id: "stems",
                name: "HTDemucs 4-Stem",
                role: "Vocals / Drums / Bass / Other isolation",
                modelFileName: "HTDemucs4Stem",
                fallbackDescription: "Real-Time 4-Band AVAudioUnitEQ Studio Mixer",
                isCoreMLInstalled: isModelAvailable(named: "HTDemucs4Stem")
            ),
            NeuralEngineSlot(
                id: "midi",
                name: "Piano Ink & Basic Pitch",
                role: "Polyphonic piano transcription & two-hand grand staff",
                modelFileName: "BasicPitch",
                fallbackDescription: "vDSP Multi-Peak Harmonic Extractor + Two-Hand Score Quantizer",
                isCoreMLInstalled: isModelAvailable(named: "BasicPitch")
            ),
            NeuralEngineSlot(
                id: "lyrics",
                name: "On-Device Lyrics",
                role: "Synced karaoke transcription",
                modelFileName: "WhisperLyrics",
                fallbackDescription: "Apple On-Device Speech Recognition",
                isCoreMLInstalled: isModelAvailable(named: "WhisperLyrics")
            )
        ]
    }
}
