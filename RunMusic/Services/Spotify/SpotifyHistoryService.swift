import Foundation
import FirebaseAuth

// MARK: - Spotify History Service

/// Handles extended streaming history import and management
@MainActor
class SpotifyHistoryService {
    static let shared = SpotifyHistoryService()
    
    private let firestoreService = FirestoreService.shared
    
    private init() {}
    
    // MARK: - Import Extended History
    
    func importExtendedStreamingHistory(from fileData: Data) async throws -> [SpotifyTrack] {
        print("📥 SpotifyHistoryService: Importing extended streaming history from JSON file")
        print("📥 File size: \(fileData.count) bytes")
        
        // Debug: Show raw JSON structure for first few characters
        if let jsonString = String(data: fileData.prefix(500), encoding: .utf8) {
            print("🔍 Raw JSON sample (first 500 chars):")
            print(jsonString)
        }
        
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            
            print("🔍 Attempting to decode JSON...")
            let streamingHistory = try decoder.decode([SpotifyExtendedStreamingHistoryItem].self, from: fileData)
            print("✅ Successfully parsed \(streamingHistory.count) streaming history items")
            
            // Debug: Show first few items
            if streamingHistory.count > 0 {
                print("🔍 Sample items from import:")
                for (index, item) in streamingHistory.prefix(3).enumerated() {
                    print("  Item \(index):")
                    print("    ts: \(item.ts?.description ?? "nil")")
                    print("    msPlayed: \(item.msPlayed ?? -1)")
                    print("    trackName: \(item.masterMetadataTrackName ?? "nil")")
                    print("    artistName: \(item.masterMetadataAlbumArtistName ?? "nil")")
                    print("    albumName: \(item.masterMetadataAlbumAlbumName ?? "nil")")
                }
            }
            
            var filteredOutCount = 0
            var shortPlayCount = 0
            var missingDataCount = 0
            
            let tracks = streamingHistory.compactMap { item -> SpotifyTrack? in
                // Skip non-music items (podcasts, audiobooks)
                if item.spotifyTrackUri == nil || item.masterMetadataTrackName == nil {
                    if item.episodeName != nil || item.audiobookTitle != nil {
                        return nil
                    }
                    missingDataCount += 1
                    return nil
                }
                
                if item.ts == nil {
                    missingDataCount += 1
                    return nil
                }
                
                if item.msPlayed == nil {
                    missingDataCount += 1
                    return nil
                }
                
                // Filter out tracks played for less than 30 seconds
                if let msPlayed = item.msPlayed, msPlayed < 30000 {
                    shortPlayCount += 1
                    return nil
                }
                
                guard let endTime = item.ts,
                      let msPlayed = item.msPlayed else {
                    filteredOutCount += 1
                    return nil
                }
                
                var track = SpotifyTrack(
                    id: item.spotifyTrackUri?.components(separatedBy: ":").last ?? UUID().uuidString,
                    name: item.masterMetadataTrackName ?? "Unknown Track",
                    artist: item.masterMetadataAlbumArtistName ?? "Unknown Artist",
                    album: item.masterMetadataAlbumAlbumName,
                    playedAt: endTime,
                    durationMs: msPlayed,
                    albumImageURL: nil // Extended history doesn't include album images
                )
                track.isFavorite = false
                track.isVisible = true
                return track
            }
            
            print("📊 IMPORT SUMMARY:")
            print("  Total items parsed: \(streamingHistory.count)")
            print("  Valid tracks created: \(tracks.count)")
            print("  Filtered out:")
            print("    - Too short (<30s): \(shortPlayCount)")
            print("    - Missing data: \(missingDataCount)")
            print("    - Podcasts/audiobooks: \(streamingHistory.count - tracks.count - shortPlayCount - missingDataCount)")
            
            return tracks
        } catch {
            print("❌ Failed to import extended streaming history: \(error)")
            
            // Provide more specific error messages
            if let decodingError = error as? DecodingError {
                switch decodingError {
                case .dataCorrupted(let context):
                    print("❌ Data corrupted at: \(context.debugDescription)")
                    throw NSError(domain: "SpotifyImportError", code: 1, userInfo: [NSLocalizedDescriptionKey: "The JSON file appears to be corrupted or invalid. Please check that you selected the correct Spotify extended streaming history files."])
                case .keyNotFound(let key, let context):
                    print("❌ Missing key '\(key.stringValue)' at: \(context.debugDescription)")
                    throw NSError(domain: "SpotifyImportError", code: 2, userInfo: [NSLocalizedDescriptionKey: "The JSON file is missing expected data fields. This may not be a Spotify extended streaming history file."])
                case .typeMismatch(let type, let context):
                    print("❌ Type mismatch for \(type) at: \(context.debugDescription)")
                    throw NSError(domain: "SpotifyImportError", code: 3, userInfo: [NSLocalizedDescriptionKey: "The JSON file has unexpected data types. Please ensure you selected Spotify extended streaming history files."])
                case .valueNotFound(let type, let context):
                    print("❌ Value not found for \(type) at: \(context.debugDescription)")
                    throw NSError(domain: "SpotifyImportError", code: 4, userInfo: [NSLocalizedDescriptionKey: "The JSON file is missing required values. This may not be a valid Spotify streaming history file."])
                @unknown default:
                    throw NSError(domain: "SpotifyImportError", code: 5, userInfo: [NSLocalizedDescriptionKey: "Failed to parse JSON file: \(error.localizedDescription)"])
                }
            } else {
                throw NSError(domain: "SpotifyImportError", code: 6, userInfo: [NSLocalizedDescriptionKey: "Failed to process file: \(error.localizedDescription)"])
            }
        }
    }
    
    func importExtendedStreamingHistoryWithProgress(from fileData: Data, progressCallback: @escaping (Double) -> Void) async throws -> [SpotifyTrack] {
        print("📥 SpotifyHistoryService: Importing extended streaming history with progress tracking")
        
        await MainActor.run { progressCallback(0.1) } // Starting
        
        let tracks = try await importExtendedStreamingHistory(from: fileData)
        
        await MainActor.run { progressCallback(1.0) } // Complete
        
        return tracks
    }
    
    func importExtendedStreamingHistoryWithLimit(
        from fileData: Data,
        trackLimit: Int,
        progressCallback: @escaping (Double) -> Void
    ) async throws -> [SpotifyTrack] {
        print("📊 SpotifyHistoryService: Importing streaming history with track limit: \(trackLimit) (taking MOST RECENT tracks)")
        
        await MainActor.run { progressCallback(0.1) } // Starting
        
        // Parse all tracks first
        let allTracks = try await importExtendedStreamingHistory(from: fileData)
        
        await MainActor.run { progressCallback(0.7) } // Parsed
        
        // Sort by playedAt (most recent first) and take limit
        let sortedTracks = allTracks.sorted { $0.playedAt > $1.playedAt }
        let limitedTracks = Array(sortedTracks.prefix(trackLimit))
        
        await MainActor.run { progressCallback(1.0) } // Complete
        
        print("✅ Imported \(limitedTracks.count) most recent tracks (from \(allTracks.count) total)")
        return limitedTracks
    }
    
    // MARK: - Store Imported Tracks
    
    func storeImportedTracks(_ newTracks: [SpotifyTrack]) async -> [SpotifyTrack] {
        print("💾 SpotifyHistoryService: Storing \(newTracks.count) imported tracks...")
        
        do {
            var allTracks: [SpotifyTrack] = []
            
            // Try Firebase first if authenticated
            if let userId = AuthViewModel.shared.currentUser?.uid {
                do {
                    let existingTracks = try await firestoreService.getImportedSpotifyTracks(userId: userId)
                    allTracks = existingTracks
                    print("☁️ Loaded \(allTracks.count) existing tracks from Firebase")
                } catch {
                    print("⚠️ Failed to load from Firebase, using local: \(error)")
                }
            }
            
            // Fallback to UserDefaults if Firebase failed or not authenticated
            if allTracks.isEmpty {
                if let data = UserDefaults.standard.data(forKey: "imported_spotify_tracks"),
                   let decoded = try? JSONDecoder().decode([SpotifyTrack].self, from: data) {
                    allTracks = decoded
                    print("📱 Loaded \(allTracks.count) existing tracks from UserDefaults")
                }
            }
            
            // Merge new tracks (avoid duplicates based on id + playedAt)
            var existingTrackSet = Set<String>()
            for track in allTracks {
                existingTrackSet.insert("\(track.id)-\(track.playedAt.timeIntervalSince1970)")
            }
            
            var mergedTracks = allTracks
            var addedCount = 0
            
            for newTrack in newTracks {
                let trackKey = "\(newTrack.id)-\(newTrack.playedAt.timeIntervalSince1970)"
                if !existingTrackSet.contains(trackKey) {
                    mergedTracks.append(newTrack)
                    existingTrackSet.insert(trackKey)
                    addedCount += 1
                }
            }
            
            print("✅ Merged \(addedCount) new tracks (total: \(mergedTracks.count))")
            
            // Store to Firebase if authenticated
            if let userId = AuthViewModel.shared.currentUser?.uid {
                do {
                    try await firestoreService.updateImportedSpotifyTracks(userId: userId, tracks: mergedTracks)
                    print("☁️ Stored \(mergedTracks.count) tracks to Firebase")
                } catch {
                    print("⚠️ Failed to store to Firebase: \(error)")
                }
            }
            
            // Also store locally as backup
            if let encoded = try? JSONEncoder().encode(mergedTracks) {
                UserDefaults.standard.set(encoded, forKey: "imported_spotify_tracks")
                print("📱 Stored \(mergedTracks.count) tracks to UserDefaults")
            }
            
            return mergedTracks
        } catch {
            print("❌ Failed to store imported tracks: \(error)")
            return newTracks
        }
    }
    
    // MARK: - Fetch Imported Tracks
    
    func fetchImportedTracksForTimeRange(startTime: Date, endTime: Date) async -> [SpotifyTrack] {
        print("🎵 SpotifyHistoryService: Fetching imported tracks for time range: \(startTime) to \(endTime)")
        
        // Use optimized date-range query from Firebase first
        if let userId = AuthViewModel.shared.currentUser?.uid {
            print("☁️ Using optimized date-range query for user: \(userId)")
            do {
                let tracks = try await firestoreService.getImportedSpotifyTracksForDateRange(
                    userId: userId,
                    startDate: startTime,
                    endDate: endTime
                )
                print("☁️ Found \(tracks.count) tracks for time range via Firebase")
                return tracks
            } catch {
                print("⚠️ Failed to fetch from Firebase, falling back to local: \(error)")
            }
        }
        
        // Fallback: Search local tracks for time range
        print("📱 Searching local tracks for time range...")
        guard let data = UserDefaults.standard.data(forKey: "imported_spotify_tracks"),
              let allTracks = try? JSONDecoder().decode([SpotifyTrack].self, from: data) else {
            print("📱 No local tracks found")
            return []
        }
        
        // Filter local tracks by time range
        let filteredTracks = allTracks.filter { track in
            track.playedAt >= startTime && track.playedAt <= endTime
        }.sorted { $0.playedAt < $1.playedAt }
        
        print("📱 Found \(filteredTracks.count) local tracks for time range")
        return filteredTracks
    }
    
    // MARK: - Track Management
    
    func hasImportedTracks() -> Bool {
        if let userId = AuthViewModel.shared.currentUser?.uid {
            // Check Firebase (async, but we can't await here)
            // For now, check UserDefaults
        }
        
        return UserDefaults.standard.data(forKey: "imported_spotify_tracks") != nil
    }
    
    func getImportedTracksFromLocal() -> [SpotifyTrack] {
        guard let data = UserDefaults.standard.data(forKey: "imported_spotify_tracks"),
              let tracks = try? JSONDecoder().decode([SpotifyTrack].self, from: data) else {
            return []
        }
        return tracks
    }
    
    func getDateRange(for tracks: [SpotifyTrack]) -> String {
        guard !tracks.isEmpty else {
            return "No tracks"
        }
        
        let sortedTracks = tracks.sorted { $0.playedAt < $1.playedAt }
        let earliest = sortedTracks.first!.playedAt
        let latest = sortedTracks.last!.playedAt
        
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        
        return "\(formatter.string(from: earliest)) - \(formatter.string(from: latest))"
    }
    
    func getImportedTracksInfo() -> (count: Int, dateRange: String) {
        let tracks = getImportedTracksFromLocal()
        return (tracks.count, getDateRange(for: tracks))
    }
    
    func clearImportedTracks() async {
        print("🗑️ SpotifyHistoryService: Clearing imported tracks...")
        
        // Clear from Firebase
        if let userId = AuthViewModel.shared.currentUser?.uid {
            do {
                try await firestoreService.deleteImportedSpotifyTracks(userId: userId)
                print("☁️ Cleared tracks from Firebase")
            } catch {
                print("⚠️ Failed to clear from Firebase: \(error)")
            }
        }
        
        // Clear from UserDefaults
        UserDefaults.standard.removeObject(forKey: "imported_spotify_tracks")
        print("📱 Cleared tracks from UserDefaults")
    }
    
    // MARK: - Sync
    
    func syncImportedTracksFromFirebase() async {
        guard let userId = AuthViewModel.shared.currentUser?.uid else {
            print("⚠️ SpotifyHistoryService: No user ID for sync")
            return
        }
        
        do {
            let firebaseTracks = try await firestoreService.getImportedSpotifyTracks(userId: userId)
            let encoded = try JSONEncoder().encode(firebaseTracks)
            UserDefaults.standard.set(encoded, forKey: "imported_spotify_tracks")
            print("✅ Synced \(firebaseTracks.count) tracks from Firebase to local")
        } catch {
            print("❌ Failed to sync from Firebase: \(error)")
        }
    }
    
    func syncImportedTracksBidirectional() async {
        guard let userId = AuthViewModel.shared.currentUser?.uid else {
            return
        }
        
        // Load from both sources
        var firebaseTracks: [SpotifyTrack] = []
        var localTracks: [SpotifyTrack] = []
        
        do {
            firebaseTracks = try await firestoreService.getImportedSpotifyTracks(userId: userId)
        } catch {
            print("⚠️ Failed to load from Firebase: \(error)")
        }
        
        if let data = UserDefaults.standard.data(forKey: "imported_spotify_tracks"),
           let decoded = try? JSONDecoder().decode([SpotifyTrack].self, from: data) {
            localTracks = decoded
        }
        
        // Merge both sets
        var allTracks: [SpotifyTrack] = []
        var trackSet = Set<String>()
        
        for track in firebaseTracks + localTracks {
            let key = "\(track.id)-\(track.playedAt.timeIntervalSince1970)"
            if !trackSet.contains(key) {
                allTracks.append(track)
                trackSet.insert(key)
            }
        }
        
        // Save merged result to both
        do {
            try await firestoreService.updateImportedSpotifyTracks(userId: userId, tracks: allTracks)
            if let encoded = try? JSONEncoder().encode(allTracks) {
                UserDefaults.standard.set(encoded, forKey: "imported_spotify_tracks")
            }
            print("✅ Bidirectional sync complete: \(allTracks.count) total tracks")
        } catch {
            print("❌ Failed to save merged tracks: \(error)")
        }
    }
}




