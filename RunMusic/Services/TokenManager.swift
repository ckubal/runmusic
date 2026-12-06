import Foundation
import FirebaseAuth

// MARK: - Token Manager Protocol

protocol TokenManagerProtocol {
    associatedtype TokenType: Codable
    
    func storeTokens(_ tokens: TokenType, serviceName: String) async throws
    func loadTokens(serviceName: String) async throws -> TokenType?
    func clearTokens(serviceName: String) async throws
    func isTokenExpired(expiresAt: Date?) -> Bool
}

// MARK: - Token Storage Models

struct SpotifyTokens: Codable {
    let accessToken: String
    let refreshToken: String?
    let expiresAt: Date?
    
    init(accessToken: String, refreshToken: String?, expiresAt: Date?) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }
}

struct StravaTokens: Codable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date
    
    init(accessToken: String, refreshToken: String, expiresAt: Date) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }
}

// MARK: - Token Manager Implementation

@MainActor
class TokenManager: ObservableObject {
    static let shared = TokenManager()
    
    private let firestoreService = FirestoreService.shared
    
    private init() {}
    
    // MARK: - Helper Methods
    
    func isTokenExpired(expiresAt: Date?) -> Bool {
        guard let expiresAt = expiresAt else { return false }
        return Date() >= expiresAt
    }
}

// MARK: - Service-Specific Token Managers

extension TokenManager {
    // MARK: - Spotify Token Management (UserDefaults only - Firebase handled by services with encryption)
    
    func storeSpotifyTokensToUserDefaults(_ tokens: SpotifyTokens) {
        UserDefaults.standard.set(tokens.accessToken, forKey: "spotify_access_token")
        if let refreshToken = tokens.refreshToken {
            UserDefaults.standard.set(refreshToken, forKey: "spotify_refresh_token")
        }
        if let expiresAt = tokens.expiresAt {
            UserDefaults.standard.set(expiresAt, forKey: "spotify_expires_at")
        }
    }
    
    func loadSpotifyTokensFromUserDefaults() -> SpotifyTokens? {
        guard let accessToken = UserDefaults.standard.string(forKey: "spotify_access_token") else {
            return nil
        }
        
        let refreshToken = UserDefaults.standard.string(forKey: "spotify_refresh_token")
        let expiresAt = UserDefaults.standard.object(forKey: "spotify_expires_at") as? Date
        
        return SpotifyTokens(accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiresAt)
    }
    
    func clearSpotifyTokensFromUserDefaults() {
        UserDefaults.standard.removeObject(forKey: "spotify_access_token")
        UserDefaults.standard.removeObject(forKey: "spotify_refresh_token")
        UserDefaults.standard.removeObject(forKey: "spotify_expires_at")
    }
    
    // MARK: - Strava Token Management (UserDefaults only - Firebase handled by services with encryption)
    
    func storeStravaTokensToUserDefaults(_ tokens: StravaTokens) {
        UserDefaults.standard.set(tokens.accessToken, forKey: "strava_access_token")
        UserDefaults.standard.set(tokens.refreshToken, forKey: "strava_refresh_token")
        UserDefaults.standard.set(tokens.expiresAt, forKey: "strava_expires_at")
    }
    
    func loadStravaTokensFromUserDefaults() -> StravaTokens? {
        guard let accessToken = UserDefaults.standard.string(forKey: "strava_access_token"),
              let refreshToken = UserDefaults.standard.string(forKey: "strava_refresh_token"),
              let expiresAt = UserDefaults.standard.object(forKey: "strava_expires_at") as? Date else {
            return nil
        }
        
        return StravaTokens(accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiresAt)
    }
    
    func clearStravaTokensFromUserDefaults() {
        UserDefaults.standard.removeObject(forKey: "strava_access_token")
        UserDefaults.standard.removeObject(forKey: "strava_refresh_token")
        UserDefaults.standard.removeObject(forKey: "strava_expires_at")
    }
}

