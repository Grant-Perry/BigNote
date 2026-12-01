//
//  SmartCapoSolver.swift
//  BigNote
//

import Foundation

nonisolated struct CapoRecommendation: Sendable, Hashable {
    let capoFret: Int
    let easeScore: Double
    let openShapeRatio: Double
    let summary: String
}

nonisolated enum SmartCapoSolver {
    /// Evaluates Capo 0...7 for a song's chord list and finds the fret yielding the easiest open shapes.
    static func recommend(
        for chords: [ChordSymbol],
        tuning: InstrumentTuning
    ) -> CapoRecommendation {
        let uniqueChords = Array(Set(chords))
        guard !uniqueChords.isEmpty, tuning.instrument.supportsCapo else {
            return CapoRecommendation(
                capoFret: 0,
                easeScore: 1.0,
                openShapeRatio: 1.0,
                summary: "No capo needed"
            )
        }

        var bestFret = 0
        var bestScore = -Double.infinity
        var bestOpenRatio = 0.0

        for capo in 0...7 {
            var totalScore = 0.0
            var openCount = 0

            for chord in uniqueChords {
                let shaped = chord.shapeForCapo(capo)
                if let topVoicing = ChordVoicingSolver.frettedVoicings(for: shaped, tuning: tuning, maxResults: 1).first {
                    totalScore += topVoicing.playabilityScore
                    if topVoicing.barreFret == nil && topVoicing.baseFret == 1 {
                        openCount += 1
                    }
                } else {
                    totalScore -= 25
                }
            }

            // Mild preference for lower capo frets when scores tie.
            let adjustedScore = (totalScore / Double(uniqueChords.count)) - Double(capo) * 1.1
            let ratio = Double(openCount) / Double(uniqueChords.count)

            if adjustedScore > bestScore {
                bestScore = adjustedScore
                bestFret = capo
                bestOpenRatio = ratio
            }
        }

        let summary: String
        if bestFret == 0 {
            summary = "Best played open (no capo)"
        } else {
            let pct = Int((bestOpenRatio * 100).rounded())
            summary = "Capo Fret \(bestFret) unlocks \(pct)% open shapes"
        }

        return CapoRecommendation(
            capoFret: bestFret,
            easeScore: bestScore,
            openShapeRatio: bestOpenRatio,
            summary: summary
        )
    }
}
