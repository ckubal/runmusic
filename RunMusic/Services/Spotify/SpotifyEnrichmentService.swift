import Foundation

// MARK: - Spotify Enrichment Service

/// Handles album art enrichment for Spotify tracks
class SpotifyEnrichmentService {
    static let shared = SpotifyEnrichmentService()
    
    private let apiService = SpotifyAPIService.shared
    
    private init() {}
    
    // MARK: - Enrich Tracks with Album Art
    
    func enrichTracksWithAlbumArt(_ tracks: [SpotifyTrack], accessToken: String) async -> [SpotifyTrack] {
        let tracksNeedingArt = tracks.filter { ($0.albumImageURL == nil || $0.albumImageURL?.isEmpty == true) && $0.album != nil }
        if tracksNeedingArt.isEmpty {
            return tracks
        }
        
        print("🎨 SpotifyEnrichmentService: Auto-enriching \(tracksNeedingArt.count) tracks with album art...")
        
        // Group by unique album+artist to minimize API calls
        let albumGroups = Dictionary(grouping: tracksNeedingArt) { track in
            "\(track.album ?? "Unknown")||\(track.artist)"
        }
        
        var updatedTracks = tracks
        var successCount = 0
        
        for (albumKey, tracksForAlbum) in albumGroups {
            let components = albumKey.components(separatedBy: "||")
            let albumName = components[0]
            let artistName = components.count > 1 ? components[1] : ""
            
            print("🎨 DEBUG: Searching for album art - Album: '\(albumName)' Artist: '\(artistName)'")
            
            do {
                // Rate limiting - 0.5 seconds between requests
                try await Task.sleep(nanoseconds: 500_000_000)
                
                let albumImageURL = try await apiService.searchForAlbumArt(album: albumName, artist: artistName, accessToken: accessToken)
                
                if let albumImageURL = albumImageURL {
                    print("🎨 DEBUG: Found album art URL: \(albumImageURL)")
                    // Update all tracks for this album
                    for track in tracksForAlbum {
                        if let index = updatedTracks.firstIndex(where: { $0.id == track.id && $0.playedAt == track.playedAt }) {
                            updatedTracks[index] = SpotifyTrack(
                                id: track.id,
                                name: track.name,
                                artist: track.artist,
                                album: track.album,
                                playedAt: track.playedAt,
                                durationMs: track.durationMs,
                                albumImageURL: albumImageURL,
                                isFavorite: track.isFavorite,
                                isVisible: track.isVisible
                            )
                            successCount += 1
                        }
                    }
                    print("✅ Enriched '\(albumName)' with album art")
                } else {
                    print("🎨 DEBUG: No album art found for '\(albumName)' by '\(artistName)'")
                }
            } catch {
                print("⚠️ Failed to enrich '\(albumName)': \(error)")
            }
        }
        
        print("🎨 Album art enrichment complete: \(successCount)/\(tracksNeedingArt.count) tracks enriched")
        return updatedTracks
    }
    
    func enrichRecentTracksWithAlbumArt(_ tracks: [SpotifyTrack], accessToken: String) async -> [SpotifyTrack] {
        print("🎨 SpotifyEnrichmentService: Enriching \(tracks.count) recent tracks with album art...")
        
        var enrichedTracks = tracks
        var successCount = 0
        
        // Process each track that needs album art
        for (index, track) in tracks.enumerated() {
            guard track.albumImageURL == nil, let album = track.album else { continue }
            
            do {
                // Small delay to respect rate limits
                try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
                
                if let albumImageURL = try await apiService.searchForAlbumArt(album: album, artist: track.artist, accessToken: accessToken) {
                    // Create enriched track with album art
                    enrichedTracks[index] = SpotifyTrack(
                        id: track.id,
                        name: track.name,
                        artist: track.artist,
                        album: track.album,
                        playedAt: track.playedAt,
                        durationMs: track.durationMs,
                        albumImageURL: albumImageURL,
                        isFavorite: track.isFavorite,
                        isVisible: track.isVisible
                    )
                    successCount += 1
                    print("✅ Enriched '\(track.name)' with album art")
                } else {
                    print("⚠️ No album art found for '\(track.name)' by \(track.artist)")
                }
            } catch {
                print("❌ Failed to enrich '\(track.name)': \(error)")
            }
        }
        
        print("🎨 Recent tracks enrichment complete: \(successCount)/\(tracks.filter { $0.albumImageURL == nil }.count) tracks enriched")
        return enrichedTracks
    }
    
    // MARK: - Enrich Imported Tracks
    
    func enrichImportedTracks(_ tracksToEnrich: [SpotifyTrack], accessToken: String) async {
        print("🎨 SpotifyEnrichmentService: Auto-enriching \(tracksToEnrich.count) specific tracks with album art...")
        
        // Group by unique album+artist to minimize API calls
        let albumGroups = Dictionary(grouping: tracksToEnrich) { track in
            "\(track.album ?? "Unknown")||\(track.artist)"
        }
        
        print("🎯 Need to search for \(albumGroups.count) unique albums for these tracks")
        
        var successCount = 0
        let rateLimitDelay: Double = 1.0 // Start with 1 second delay for auto-enrichment
        
        // Process each unique album
        for (albumKey, tracksForAlbum) in albumGroups {
            let components = albumKey.components(separatedBy: "||")
            let albumName = components[0]
            let artistName = components[1]
            
            print("🔍 Auto-searching for album art: '\(albumName)' by \(artistName)")
            
            do {
                // Rate limiting - be more conservative for auto-enrichment
                try await Task.sleep(nanoseconds: UInt64(rateLimitDelay * 1_000_000_000))
                
                if let albumImageURL = try await apiService.searchForAlbumArt(album: albumName, artist: artistName, accessToken: accessToken) {
                    successCount += tracksForAlbum.count
                    print("✅ Auto-enriched '\(albumName)' - updated \(tracksForAlbum.count) tracks")
                } else {
                    print("⚠️ No album art found for '\(albumName)' by \(artistName)")
                }
            } catch {
                print("❌ Error auto-searching for '\(albumName)': \(error)")
                
                // If we hit rate limits, increase delay and break to avoid more failures
                if error.localizedDescription.contains("429") || error.localizedDescription.contains("rate limit") {
                    print("⏰ Rate limited - stopping auto-enrichment for now")
                    break
                }
            }
        }
        
        print("✅ Auto-enrichment complete! Updated \(successCount) tracks with album art")
    }
}




