import Foundation
import Combine

// MARK: - Strava Service Protocol

protocol StravaServiceProtocol: ObservableObject {
    var isAuthenticated: Bool { get }
    var accessToken: String? { get }
    var athlete: StravaAthlete? { get }
    
    func fetchActivities(page: Int, perPage: Int) async throws -> [StravaActivity]
    func fetchDetailedActivity(id: Int) async throws -> StravaDetailedActivity
    func fetchActivityStreams(id: Int, types: [String]) async throws -> [StravaStream]
    func syncWithFirebase() async
    func logout()
}

// MARK: - Spotify Service Protocol

protocol SpotifyServiceProtocol: ObservableObject {
    var isAuthenticated: Bool { get }
    var accessToken: String? { get }
    var userProfile: SpotifyUserProfile? { get }
    
    func fetchRecentlyPlayed(startTime: Date, endTime: Date) async throws -> [SpotifyTrack]
    func fetchRecentTracks(limit: Int) async throws -> [SpotifyTrack]
    func fetchImportedTracksForTimeRange(startTime: Date, endTime: Date) async -> [SpotifyTrack]
    func storeImportedTracks(_ tracks: [SpotifyTrack]) async -> [SpotifyTrack]
    func enrichTracksWithAlbumArt(_ tracks: [SpotifyTrack]) async -> [SpotifyTrack]
    func syncWithFirebase() async
    func logout()
}

// MARK: - Firestore Service Protocol

protocol FirestoreServiceProtocol {
    func getUserProfile(userId: String) async throws -> UserProfile?
    func saveRunCustomization(userId: String, runId: String, customization: RunCustomization) async throws
    func getRunCustomization(userId: String, runId: String) async throws -> RunCustomization?
    func userProfileExists(userId: String) async throws -> Bool
}

// MARK: - Conformance Extensions

extension StravaService: StravaServiceProtocol {}
extension SpotifyService: SpotifyServiceProtocol {}
extension FirestoreService: FirestoreServiceProtocol {}

