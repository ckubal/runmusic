import Foundation
import SwiftUI
import FirebaseAuth

// MARK: - Spotify Authentication Service

/// Handles Spotify OAuth authentication and token management
@MainActor
class SpotifyAuthService: ObservableObject {
    static let shared = SpotifyAuthService()
    
    private let clientID = "c38b1724640d4af6b13aec892cf01a2c"
    private let clientSecret = "2e15a2c6cff24158baf48a68ba769fa4"
    private let redirectURI = "runthetunes://spotify-auth"
    
    @Published var isAuthenticated = false
    @Published var accessToken: String?
    @Published var userProfile: SpotifyUserProfile?
    
    private var refreshToken: String?
    private var tokenExpiresAt: Date?
    
    private let tokenManager = TokenManager.shared
    
    private init() {
        loadStoredCredentials()
    }
    
    // MARK: - Authentication
    
    var authURL: URL? {
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: "user-read-recently-played user-read-playback-state user-read-currently-playing user-top-read streaming"),
            URLQueryItem(name: "show_dialog", value: "true"),
            URLQueryItem(name: "state", value: UUID().uuidString)
        ]
        return components?.url
    }
    
    func handleAuthCallback(url: URL) async {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
            print("❌ SpotifyAuthService: Invalid callback URL")
            return
        }
        
        await exchangeCodeForToken(code: code)
    }
    
    private func exchangeCodeForToken(code: String) async {
        guard let url = URL(string: "https://accounts.spotify.com/api/token") else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        let credentials = "\(clientID):\(clientSecret)"
        let credentialsData = credentials.data(using: .utf8)!
        let base64Credentials = credentialsData.base64EncodedString()
        request.setValue("Basic \(base64Credentials)", forHTTPHeaderField: "Authorization")
        
        let bodyParams = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI
        ]
        
        let bodyString = bodyParams.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
        request.httpBody = bodyString.data(using: .utf8)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse {
                print("🔍 SPOTIFY AUTH: Response status: \(httpResponse.statusCode)")
            }
            
            let authResponse = try JSONDecoder().decode(SpotifyAuthResponse.self, from: data)
            
            accessToken = authResponse.accessToken
            refreshToken = authResponse.refreshToken
            tokenExpiresAt = Date().addingTimeInterval(TimeInterval(authResponse.expiresIn))
            isAuthenticated = true
            
            storeCredentials(authResponse)
            fetchUserProfile()
            
            // Store to Firebase in background
            Task.detached(priority: .background) {
                await self.storeTokensToFirebase(
                    accessToken: authResponse.accessToken,
                    refreshToken: authResponse.refreshToken,
                    expiresAt: Date().addingTimeInterval(TimeInterval(authResponse.expiresIn))
                )
            }
        } catch {
            print("❌ SpotifyAuthService: Failed to exchange code for token: \(error.localizedDescription)")
        }
    }
    
    func refreshTokenIfNeeded() async -> Bool {
        guard let tokenExpiresAt = tokenExpiresAt else {
            return accessToken != nil
        }
        
        if accessToken != nil && refreshToken == nil {
            isAuthenticated = false
            return false
        }
        
        let isExpired = tokenManager.isTokenExpired(expiresAt: tokenExpiresAt)
        
        if !isExpired {
            return accessToken != nil
        }
        
        guard let refreshToken = refreshToken else {
            isAuthenticated = false
            return false
        }
        
        print("🔄 SpotifyAuthService: Token expired, attempting refresh...")
        
        let url = URL(string: "https://accounts.spotify.com/api/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        
        let credentials = "\(clientID):\(clientSecret)"
        let credentialsData = credentials.data(using: .utf8)!
        let base64Credentials = credentialsData.base64EncodedString()
        request.setValue("Basic \(base64Credentials)", forHTTPHeaderField: "Authorization")
        
        let bodyParams = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken
        ]
        
        let bodyString = bodyParams.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
        request.httpBody = bodyString.data(using: .utf8)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 {
                let authResponse = try JSONDecoder().decode(SpotifyAuthResponse.self, from: data)
                
                accessToken = authResponse.accessToken
                isAuthenticated = true
                
                if let newRefreshToken = authResponse.refreshToken {
                    refreshToken = newRefreshToken
                }
                
                tokenExpiresAt = Date().addingTimeInterval(TimeInterval(authResponse.expiresIn))
                storeCredentials(authResponse)
                
                return true
            } else {
                print("❌ SpotifyAuthService: Token refresh failed with status: \(httpResponse?.statusCode ?? 0)")
                isAuthenticated = false
                return false
            }
        } catch {
            print("❌ SpotifyAuthService: Token refresh error: \(error)")
            isAuthenticated = false
            return false
        }
    }
    
    func logout() {
        accessToken = nil
        refreshToken = nil
        tokenExpiresAt = nil
        userProfile = nil
        isAuthenticated = false
        clearStoredCredentials()
    }
    
    // MARK: - Token Storage
    
    private func storeCredentials(_ authResponse: SpotifyAuthResponse) {
        let expirationDate = Date().addingTimeInterval(TimeInterval(authResponse.expiresIn))
        let refreshTokenToStore = authResponse.refreshToken ?? refreshToken
        let tokens = SpotifyTokens(
            accessToken: authResponse.accessToken,
            refreshToken: refreshTokenToStore,
            expiresAt: expirationDate
        )
        tokenManager.storeSpotifyTokensToUserDefaults(tokens)
        
        // Store to Firebase with encryption
        Task {
            await storeTokensToFirebase(
                accessToken: authResponse.accessToken,
                refreshToken: refreshTokenToStore,
                expiresAt: expirationDate
            )
        }
    }
    
    private func loadStoredCredentials() {
        if let tokens = tokenManager.loadSpotifyTokensFromUserDefaults() {
            accessToken = tokens.accessToken
            refreshToken = tokens.refreshToken
            tokenExpiresAt = tokens.expiresAt
            isAuthenticated = accessToken != nil
            
            if isAuthenticated {
                fetchUserProfile()
            }
        }
    }
    
    private func clearStoredCredentials() {
        tokenManager.clearSpotifyTokensFromUserDefaults()
    }
    
    // MARK: - Firebase Token Sync
    
    private func storeTokensToFirebase(accessToken: String, refreshToken: String?, expiresAt: Date) async {
        let userId = AuthViewModel.shared.currentUser?.uid
        guard let userId = userId else { return }
        
        do {
            let tokens = StorableTokens(
                accessToken: accessToken,
                refreshToken: refreshToken,
                expiresAt: expiresAt
            )
            
            let tokensData = try JSONEncoder().encode(tokens)
            let tokensString = String(data: tokensData, encoding: .utf8) ?? ""
            let encryptedToken = try TokenEncryption.shared.encryptTokenString(tokensString, userId: userId)
            
            try await FirestoreService.shared.storeEncryptedToken(
                userId: userId,
                service: "spotify",
                token: encryptedToken
            )
        } catch {
            print("❌ SpotifyAuthService: Failed to store tokens to Firebase: \(error.localizedDescription)")
        }
    }
    
    private func loadTokensFromFirebase() async -> Bool {
        let userId = AuthViewModel.shared.currentUser?.uid
        guard let userId = userId else { return false }
        
        do {
            guard let encryptedToken = try await FirestoreService.shared.getEncryptedToken(
                userId: userId,
                service: "spotify"
            ) else {
                return false
            }
            
            let tokensString = try TokenEncryption.shared.decryptTokenString(
                encryptedToken: encryptedToken,
                userId: userId
            )
            
            guard let tokensData = tokensString.data(using: .utf8),
                  let tokens = try? JSONDecoder().decode(StorableTokens.self, from: tokensData) else {
                return false
            }
            
            accessToken = tokens.accessToken
            refreshToken = tokens.refreshToken
            tokenExpiresAt = tokens.expiresAt
            isAuthenticated = true
            
            // Sync to UserDefaults
            let spotifyTokens = SpotifyTokens(
                accessToken: tokens.accessToken,
                refreshToken: tokens.refreshToken,
                expiresAt: tokens.expiresAt
            )
            tokenManager.storeSpotifyTokensToUserDefaults(spotifyTokens)
            
            return true
        } catch {
            print("❌ SpotifyAuthService: Failed to load tokens from Firebase: \(error)")
            return false
        }
    }
    
    func syncWithFirebase() async {
        if await loadTokensFromFirebase() {
            if let expiresAt = tokenExpiresAt, tokenManager.isTokenExpired(expiresAt: expiresAt) {
                _ = await refreshTokenIfNeeded()
            }
            fetchUserProfile()
        }
    }
    
    // MARK: - User Profile
    
    private func fetchUserProfile() {
        guard let accessToken = accessToken else { return }
        
        guard let url = URL(string: "https://api.spotify.com/v1/me") else { return }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let data = data,
                  let profile = try? JSONDecoder().decode(SpotifyUserProfile.self, from: data) else {
                return
            }
            
            Task { @MainActor in
                self?.userProfile = profile
            }
        }.resume()
    }
}

