import Foundation

// MARK: - Spotify API Service

/// Handles all Spotify API calls (recently played, tracks, etc.)
class SpotifyAPIService {
    static let shared = SpotifyAPIService()
    
    private let baseURL = "https://api.spotify.com/v1"
    
    private init() {}
    
    // MARK: - API Request Helper
    
    private func makeRequest(endpoint: String, accessToken: String) throws -> URLRequest {
        guard let url = URL(string: "\(baseURL)\(endpoint)") else {
            throw SpotifyAPIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        return request
    }
    
    // MARK: - Recently Played Tracks
    
    func fetchRecentlyPlayed(startTime: Date, endTime: Date, accessToken: String) async throws -> [SpotifyTrack] {
        let startTimestamp = Int(startTime.timeIntervalSince1970 * 1000)
        let endTimestamp = Int(endTime.timeIntervalSince1970 * 1000)
        
        var components = URLComponents(string: "\(baseURL)/me/player/recently-played")
        components?.queryItems = [
            URLQueryItem(name: "limit", value: "50"),
            URLQueryItem(name: "after", value: "\(startTimestamp)")
        ]
        
        guard let url = components?.url else {
            throw SpotifyAPIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SpotifyAPIError.requestFailed
        }
        
        guard httpResponse.statusCode == 200 else {
            throw SpotifyAPIError.httpError(httpResponse.statusCode)
        }
        
        let responseData = try JSONDecoder().decode(SpotifyRecentlyPlayedResponse.self, from: data)
        
        // Convert to SpotifyTrack array
        let tracks = responseData.items.compactMap { item -> SpotifyTrack? in
            DataConversionService.shared.convertSpotifyTrackToSpotifyTrack(item)
        }
        
        // Filter by endTime with timezone-aware comparison
        let buffer: TimeInterval = 5 * 60 // 5 minutes
        let startTimeUTC = startTime.timeIntervalSince1970
        let endTimeUTC = endTime.timeIntervalSince1970
        
        let filteredTracks = tracks.filter { track in
            let trackTimeUTC = track.playedAt.timeIntervalSince1970
            return (trackTimeUTC >= startTimeUTC - buffer) && (trackTimeUTC <= endTimeUTC + buffer)
        }
        
        return filteredTracks.sorted { $0.playedAt < $1.playedAt }
    }
    
    // MARK: - Recent Tracks
    
    func fetchRecentTracks(limit: Int, accessToken: String) async throws -> [SpotifyTrack] {
        var components = URLComponents(string: "\(baseURL)/me/player/recently-played")
        components?.queryItems = [
            URLQueryItem(name: "limit", value: "\(limit)")
        ]
        
        guard let url = components?.url else {
            throw SpotifyAPIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw SpotifyAPIError.requestFailed
        }
        
        let responseData = try JSONDecoder().decode(SpotifyRecentlyPlayedResponse.self, from: data)
        
        return responseData.items.compactMap { item -> SpotifyTrack? in
            DataConversionService.shared.convertSpotifyTrackToSpotifyTrack(item)
        }
    }
    
    // MARK: - Top Tracks
    
    func fetchTopTracks(timeRange: String, accessToken: String) async throws -> [SpotifyTrack] {
        var components = URLComponents(string: "\(baseURL)/me/top/tracks")
        components?.queryItems = [
            URLQueryItem(name: "time_range", value: timeRange),
            URLQueryItem(name: "limit", value: "50")
        ]
        
        guard let url = components?.url else {
            throw SpotifyAPIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw SpotifyAPIError.requestFailed
        }
        
        let responseData = try JSONDecoder().decode(SpotifyTopTracksResponse.self, from: data)
        
        // Convert to SpotifyTrack (top tracks don't have playedAt, use current time)
        let now = Date()
        return responseData.items.map { item in
            SpotifyTrack(
                id: item.id,
                name: item.name,
                artist: item.artists.first?.name ?? "Unknown Artist",
                album: item.album.name,
                playedAt: now,
                durationMs: item.durationMs,
                albumImageURL: item.album.images.first?.url
            )
        }
    }
    
    // MARK: - Currently Playing
    
    func fetchCurrentlyPlaying(accessToken: String) async throws -> SpotifyTrack? {
        guard let url = URL(string: "\(baseURL)/me/player/currently-playing") else {
            throw SpotifyAPIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SpotifyAPIError.requestFailed
        }
        
        if httpResponse.statusCode == 204 {
            // No content - nothing playing
            return nil
        }
        
        guard httpResponse.statusCode == 200 else {
            throw SpotifyAPIError.httpError(httpResponse.statusCode)
        }
        
        let responseData = try JSONDecoder().decode(SpotifyCurrentlyPlayingResponse.self, from: data)
        
        guard let item = responseData.item else {
            return nil
        }
        
        return SpotifyTrack(
            id: item.id,
            name: item.name,
            artist: item.artists.first?.name ?? "Unknown Artist",
            album: item.album.name,
            playedAt: Date(),
            durationMs: item.durationMs,
            albumImageURL: item.album.images.first?.url
        )
    }
    
    // MARK: - Search (for album art)
    
    func searchForAlbumArt(album: String, artist: String, accessToken: String) async throws -> String? {
        // Clean up search terms
        let cleanAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Build search query - prioritize exact matches
        let query = "album:\"\(cleanAlbum)\" artist:\"\(cleanArtist)\""
        
        var components = URLComponents(string: "\(baseURL)/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "type", value: "album"),
            URLQueryItem(name: "limit", value: "1")
        ]
        
        guard let url = components?.url else {
            throw SpotifyAPIError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw SpotifyAPIError.requestFailed
        }
        
        if httpResponse.statusCode == 429 {
            throw SpotifyAPIError.httpError(429) // Rate limited
        }
        
        if httpResponse.statusCode != 200 {
            throw SpotifyAPIError.httpError(httpResponse.statusCode)
        }
        
        // Parse search results using JSONSerialization (matching existing implementation)
        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
           let albums = json["albums"] as? [String: Any],
           let items = albums["items"] as? [[String: Any]],
           let firstAlbum = items.first,
           let images = firstAlbum["images"] as? [[String: Any]],
           let firstImage = images.first,
           let imageURL = firstImage["url"] as? String {
            return imageURL
        }
        
        return nil
    }
}

// MARK: - Spotify API Errors

enum SpotifyAPIError: LocalizedError {
    case invalidURL
    case requestFailed
    case httpError(Int)
    case decodingError
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid API URL"
        case .requestFailed:
            return "API request failed"
        case .httpError(let code):
            return "HTTP error: \(code)"
        case .decodingError:
            return "Failed to decode API response"
        }
    }
}

