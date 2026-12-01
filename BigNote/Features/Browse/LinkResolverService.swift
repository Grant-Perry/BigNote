//
//  LinkResolverService.swift
//  BigNote
//

import Foundation

nonisolated struct ResolvedOnlineTrack: Sendable, Hashable {
    let title: String
    let artist: String
    let sourceType: SongSourceType
    let canonicalURL: URL
    let youtubeSearchURL: URL?
}

nonisolated enum LinkResolverError: LocalizedError {
    case invalidURL
    case metadataUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Please enter a valid YouTube, SoundCloud, or Spotify link."
        case .metadataUnavailable: "Could not resolve track metadata from this link."
        }
    }
}

nonisolated enum LinkResolverService {
    /// Resolves YouTube, SoundCloud, or Spotify links using public oEmbed endpoints.
    /// For Spotify links, automatically builds a YouTube match query (mirroring Chord ai's workflow).
    static func resolve(urlString: String) async throws -> ResolvedOnlineTrack {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let host = url.host?.lowercased() else {
            throw LinkResolverError.invalidURL
        }

        if host.contains("spotify.com") {
            let meta = try await fetchOEmbed(endpoint: "https://open.spotify.com/oembed", target: url)
            let searchQuery = meta.title.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? meta.title
            let ytSearch = URL(string: "https://m.youtube.com/results?search_query=\(searchQuery)")
            return ResolvedOnlineTrack(
                title: meta.title,
                artist: meta.author ?? "Spotify Match",
                sourceType: .spotifyMatch,
                canonicalURL: url,
                youtubeSearchURL: ytSearch
            )
        } else if host.contains("youtube.com") || host.contains("youtu.be") {
            let meta = try? await fetchOEmbed(endpoint: "https://www.youtube.com/oembed", target: url)
            return ResolvedOnlineTrack(
                title: meta?.title ?? "YouTube Track",
                artist: meta?.author ?? "YouTube",
                sourceType: .youtube,
                canonicalURL: url,
                youtubeSearchURL: nil
            )
        } else if host.contains("soundcloud.com") {
            let meta = try? await fetchOEmbed(endpoint: "https://soundcloud.com/oembed", target: url)
            return ResolvedOnlineTrack(
                title: meta?.title ?? "SoundCloud Track",
                artist: meta?.author ?? "SoundCloud",
                sourceType: .soundCloud,
                canonicalURL: url,
                youtubeSearchURL: nil
            )
        }

        throw LinkResolverError.invalidURL
    }

    private struct OEmbedPayload: Decodable {
        let title: String
        let author_name: String?
    }

    private static func fetchOEmbed(endpoint: String, target: URL) async throws -> (title: String, author: String?) {
        var components = URLComponents(string: endpoint)
        components?.queryItems = [
            URLQueryItem(name: "url", value: target.absoluteString),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let requestURL = components?.url else {
            throw LinkResolverError.metadataUnavailable
        }

        let (data, response) = try await URLSession.shared.data(from: requestURL)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw LinkResolverError.metadataUnavailable
        }
        let decoded = try JSONDecoder().decode(OEmbedPayload.self, from: data)
        return (decoded.title, decoded.author_name)
    }
}
