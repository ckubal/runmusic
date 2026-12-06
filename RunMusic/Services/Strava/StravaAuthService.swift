import Foundation
import SwiftUI
import FirebaseAuth
import FirebaseFirestore

// MARK: - Strava Authentication Service

/// Handles Strava OAuth authentication and token management
@MainActor
class StravaAuthService: ObservableObject {
    static let shared = StravaAuthService()
    
    private let clientID = "170240"
    private let clientSecret = "3e3088e5a4b2420aa9a0817d9b2010d554896f15"
    private let redirectURI = "runthetunes://runthetunes.app"
    
    @Published var isAuthenticated = false
    @Published var accessToken: String?
    @Published var athlete: StravaAthlete?
    
    private var refreshToken: String?
    private var tokenExpiresAt: Date?
    private let tokenManager = TokenManager.shared
    
    private init() {
        loadStoredCredentials()
    }
    
    // MARK: - Authentication
    
    var authURL: URL? {
        var components = URLComponents(string: "https://www.strava.com/oauth/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "approval_prompt", value: "auto"),
            URLQueryItem(name: "scope", value: "read,activity:read_all")
        ]
        return components?.url
    }
    
    var nativeAuthURL: URL? {
        let urlString = "strava://oauth/authorize?client_id=\(clientID)&redirect_uri=\(redirectURI.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? redirectURI)&response_type=code&scope=read,activity:read_all"
        return URL(string: urlString)
    }
    
    private func canOpenStravaApp() -> Bool {
        guard let stravaURL = URL(string: "strava://") else { return false }
        return UIApplication.shared.canOpenURL(stravaURL)
    }
    
    func authenticate(preferNative: Bool = false) {
        print("🔵 StravaAuthService: Starting authentication (preferNative: \(preferNative))")
        
        if preferNative && canOpenStravaApp() {
            guard let nativeURL = nativeAuthURL else {
                print("❌ StravaAuthService: Failed to create native auth URL")
                return
            }
            print("📱 StravaAuthService: Attempting native Strava app auth")
            UIApplication.shared.open(nativeURL) { success in
                Task { @MainActor in
                    print("📱 StravaAuthService: Native app open result: \(success)")
                    if !success {
                        print("⚠️ StravaAuthService: Native auth failed, should fallback to web")
                    }
                }
            }
        } else {
            print("🌐 StravaAuthService: Using web authentication")
        }
    }
    
    func handleAuthCallback(url: URL) {
        print("🔄 StravaAuthService: Handling auth callback with URL: \(url)")
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
            print("❌ StravaAuthService: Failed to extract code from callback URL")
            return
        }
        
        print("✅ StravaAuthService: Got auth code, exchanging for token")
        Task {
            await exchangeCodeForToken(code: code)
        }
    }
    
    private func exchangeCodeForToken(code: String) async {
        guard let url = URL(string: "https://www.strava.com/oauth/token") else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body = [
            "client_id": clientID,
            "client_secret": clientSecret,
            "code": code,
            "grant_type": "authorization_code"
        ]
        
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                print("❌ StravaAuthService: Token exchange failed")
                return
            }
            
            let authResponse = try JSONDecoder().decode(StravaAuthResponse.self, from: data)
            
            accessToken = authResponse.accessToken
            athlete = authResponse.athlete
            isAuthenticated = true
            refreshToken = authResponse.refreshToken
            tokenExpiresAt = Date().addingTimeInterval(TimeInterval(authResponse.expiresIn))
            
            storeCredentials(authResponse)
            
            // Store to Firebase in background
            Task.detached(priority: .background) {
                await self.storeTokensToFirebase(
                    accessToken: authResponse.accessToken,
                    refreshToken: authResponse.refreshToken,
                    expiresAt: Date().addingTimeInterval(TimeInterval(authResponse.expiresIn))
                )
            }
        } catch {
            print("❌ StravaAuthService: Failed to exchange code for token: \(error)")
        }
    }
    
    func refreshAccessToken() async throws {
        guard let refreshToken = refreshToken else {
            throw StravaError.notAuthenticated
        }
        
        guard let url = URL(string: "https://www.strava.com/oauth/token") else {
            throw StravaError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body = [
            "client_id": clientID,
            "client_secret": clientSecret,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ]
        
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw StravaError.requestFailed
        }
        
        let authResponse = try JSONDecoder().decode(StravaAuthResponse.self, from: data)
        
        accessToken = authResponse.accessToken
        self.refreshToken = authResponse.refreshToken
        tokenExpiresAt = Date().addingTimeInterval(TimeInterval(authResponse.expiresIn))
        isAuthenticated = true
        
        storeCredentials(authResponse)
        
        // Store to Firebase
        await storeTokensToFirebase(
            accessToken: authResponse.accessToken,
            refreshToken: authResponse.refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(authResponse.expiresIn))
        )
    }
    
    func ensureValidAccessToken() async throws {
        guard let tokenExpiresAt = tokenExpiresAt else {
            if accessToken == nil {
                throw StravaError.notAuthenticated
            }
            return
        }
        
        if tokenManager.isTokenExpired(expiresAt: tokenExpiresAt) {
            print("🔄 StravaAuthService: Token expired, refreshing...")
            try await refreshAccessToken()
        }
    }
    
    func logout() {
        accessToken = nil
        refreshToken = nil
        tokenExpiresAt = nil
        athlete = nil
        isAuthenticated = false
        clearStoredCredentials()
    }
    
    // MARK: - Token Storage
    
    private func storeCredentials(_ authResponse: StravaAuthResponse) {
        let expirationDate = Date().addingTimeInterval(TimeInterval(authResponse.expiresIn))
        let tokens = StravaTokens(
            accessToken: authResponse.accessToken,
            refreshToken: authResponse.refreshToken,
            expiresAt: expirationDate
        )
        tokenManager.storeStravaTokensToUserDefaults(tokens)
    }
    
    private func loadStoredCredentials() {
        if let tokens = tokenManager.loadStravaTokensFromUserDefaults() {
            accessToken = tokens.accessToken
            refreshToken = tokens.refreshToken
            tokenExpiresAt = tokens.expiresAt
            isAuthenticated = accessToken != nil
            
            if isAuthenticated {
                Task {
                    await fetchAthleteData()
                }
            }
        }
    }
    
    private func clearStoredCredentials() {
        tokenManager.clearStravaTokensFromUserDefaults()
    }
    
    // MARK: - Firebase Token Sync
    
    private func storeTokensToFirebase(accessToken: String, refreshToken: String, expiresAt: Date) async {
        guard let userId = Auth.auth().currentUser?.uid else {
            print("📱 StravaAuthService: No Firebase user, skipping token sync")
            return
        }
        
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
                service: "strava",
                token: encryptedToken
            )
            
            // Also store unencrypted copy for public homepage endpoint
            try await Firestore.firestore()
                .collection("users")
                .document(userId)
                .collection("tokens")
                .document("strava_public")
                .setData([
                    "accessToken": accessToken,
                    "refreshToken": refreshToken,
                    "expiresAt": Timestamp(date: expiresAt),
                    "service": "strava",
                    "isPublicEndpoint": true,
                    "createdAt": Timestamp(date: Date()),
                    "athleteId": athlete?.id ?? 0
                ], merge: true)
            
            print("✅ StravaAuthService: Tokens stored to Firebase")
        } catch {
            print("❌ StravaAuthService: Failed to store tokens to Firebase: \(error)")
        }
    }
    
    private func loadTokensFromFirebase() async -> Bool {
        guard let userId = Auth.auth().currentUser?.uid else {
            return false
        }
        
        do {
            guard let encryptedToken = try await FirestoreService.shared.getEncryptedToken(
                userId: userId,
                service: "strava"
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
            let stravaTokens = StravaTokens(
                accessToken: tokens.accessToken,
                refreshToken: tokens.refreshToken,
                expiresAt: tokens.expiresAt
            )
            tokenManager.storeStravaTokensToUserDefaults(stravaTokens)
            
            return true
        } catch {
            print("❌ StravaAuthService: Failed to load tokens from Firebase: \(error)")
            return false
        }
    }
    
    func syncWithFirebase() async {
        if await loadTokensFromFirebase() {
            if let expiresAt = tokenExpiresAt, tokenManager.isTokenExpired(expiresAt: expiresAt) {
                do {
                    try await refreshAccessToken()
                } catch {
                    print("❌ StravaAuthService: Failed to refresh token: \(error)")
                }
            }
            await fetchAthleteData()
        }
    }
    
    // MARK: - Athlete Data
    
    private func fetchAthleteData() async {
        guard let accessToken = accessToken else { return }
        
        guard let url = URL(string: "https://www.strava.com/api/v3/athlete") else { return }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let athlete = try JSONDecoder().decode(StravaAthlete.self, from: data)
            self.athlete = athlete
        } catch {
            print("❌ StravaAuthService: Failed to fetch athlete data: \(error)")
        }
    }
}




