//
//  BigNoteAppFooterView.swift
//  BigNote
//

import SwiftUI

/// App-level version and attribution strings read from the main bundle.
enum BigNoteAppConstants {
    nonisolated static var appMarketingVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
    }

    nonisolated static var appBuildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
    }

    nonisolated static var appVersionLine: String {
        "Version \(appMarketingVersion) (\(appBuildNumber))"
    }

    nonisolated static var copyrightLine: String {
        let year = Calendar.current.component(.year, from: .now)
        return "Copyright © \(year) Cre8vPlanet Studios, LLC. - All rights reserved."
    }

    nonisolated static var compactFooterLine: String {
        let year = Calendar.current.component(.year, from: .now)
        return "v\(appMarketingVersion) (\(appBuildNumber)) · © \(year) Cre8vPlanet Studios, LLC."
    }

    nonisolated static var versionAndCopyrightFooter: String {
        "\(appVersionLine)\n\(copyrightLine)"
    }
}

/// Version and copyright footer anchored in the bottom safe area above the tab bar.
struct BigNoteAppFooterView: View {
    enum Style: Sendable {
        case full
        case compact
    }

    var style: Style = .full

    var body: some View {
        Group {
            switch style {
            case .full:
                VStack(spacing: 2) {
                    Text(BigNoteAppConstants.appVersionLine)
                    Text(BigNoteAppConstants.copyrightLine)
                }
                .font(.system(size: 9, weight: .regular))

            case .compact:
                Text(BigNoteAppConstants.compactFooterLine)
                    .font(.system(size: 8, weight: .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Color.white.opacity(0.36))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(BigNoteAppConstants.appVersionLine). \(BigNoteAppConstants.copyrightLine)")
    }
}

private struct BigNoteAppFooterScrim: View {
    var body: some View {
        LinearGradient(
            colors: [
                Color.bigNoteObsidian.opacity(0),
                Color.bigNoteObsidian.opacity(0.70),
                Color.bigNoteObsidian.opacity(0.92)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .padding(.top, -16)
        .allowsHitTesting(false)
    }
}

extension View {
    /// Pins the version and copyright whisper into the bottom safe area with a soft fade scrim.
    func bigNoteAppFooter(_ style: BigNoteAppFooterView.Style = .full) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            BigNoteAppFooterView(style: style)
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 2)
                .background { BigNoteAppFooterScrim() }
        }
    }
}

#Preview {
    ZStack {
        BigNoteSceneBackground()
        VStack(spacing: 24) {
            BigNoteAppFooterView()
            BigNoteAppFooterView(style: .compact)
        }
    }
    .preferredColorScheme(.dark)
}
