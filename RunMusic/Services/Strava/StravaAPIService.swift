import Foundation

// MARK: - Strava API Service

/// Handles all Strava API calls (activities, streams, etc.)
class StravaAPIService {
    static let shared = StravaAPIService()
    
    private let baseURL = "https://www.strava.com/api/v3"
    
    private init() {}
    
    // MARK: - API Request Helper
    
    private func makeRequest(endpoint: String, accessToken: String) throws -> URLRequest {
        guard let url = URL(string: "\(baseURL)\(endpoint)") else {
            throw StravaError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        return request
    }
    
    // MARK: - Activities
    
    func fetchActivities(page: Int, perPage: Int, accessToken: String) async throws -> [StravaActivity] {
        var components = URLComponents(string: "\(baseURL)/athlete/activities")
        components?.queryItems = [
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "per_page", value: "\(perPage)")
        ]
        
        guard let url = components?.url else {
            throw StravaError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw StravaError.requestFailed
        }
        
        guard httpResponse.statusCode == 200 else {
            throw StravaError.httpError(httpResponse.statusCode)
        }
        
        let activities = try JSONDecoder().decode([StravaActivity].self, from: data)
        return activities
    }
    
    // MARK: - Detailed Activity
    
    func fetchDetailedActivity(id: Int, accessToken: String) async throws -> StravaDetailedActivity {
        guard let url = URL(string: "\(baseURL)/activities/\(id)") else {
            throw StravaError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw StravaError.requestFailed
        }
        
        guard httpResponse.statusCode == 200 else {
            throw StravaError.httpError(httpResponse.statusCode)
        }
        
        let activity = try JSONDecoder().decode(StravaDetailedActivity.self, from: data)
        return activity
    }
    
    // MARK: - Activity Streams
    
    func fetchActivityStreams(id: Int, types: [String], accessToken: String) async throws -> [StravaStream] {
        let typesString = types.joined(separator: ",")
        
        var components = URLComponents(string: "\(baseURL)/activities/\(id)/streams")
        components?.queryItems = [
            URLQueryItem(name: "keys", value: typesString),
            URLQueryItem(name: "key_by_type", value: "true")
        ]
        
        guard let url = components?.url else {
            throw StravaError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw StravaError.requestFailed
        }
        
        guard httpResponse.statusCode == 200 else {
            throw StravaError.httpError(httpResponse.statusCode)
        }
        
        // Strava streams API returns a dictionary keyed by type
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw StravaError.decodingError
        }
        
        var streams: [StravaStream] = []
        
        for (type, streamData) in json {
            guard let streamDict = streamData as? [String: Any],
                  let dataArray = streamDict["data"] as? [Any] else {
                continue
            }
            
            let stream = StravaStream(
                type: type,
                data: dataArray,
                seriesType: streamDict["series_type"] as? String ?? "distance",
                originalSize: streamDict["original_size"] as? Int ?? dataArray.count,
                resolution: streamDict["resolution"] as? String ?? "high"
            )
            streams.append(stream)
        }
        
        return streams
    }
    
    // MARK: - Retry Logic
    
    func performRequestWithRetry<T>(_ operation: @escaping () async throws -> T) async throws -> T {
        let maxRetries = 3
        var lastError: Error?
        
        for attempt in 1...maxRetries {
            do {
                return try await operation()
            } catch {
                lastError = error
                
                // Check if it's a rate limit error
                if let stravaError = error as? StravaError,
                   case .httpError(let code) = stravaError,
                   code == 429 {
                    // Rate limited - exponential backoff
                    let delay = pow(2.0, Double(attempt)) // 2, 4, 8 seconds
                    print("⏰ StravaAPIService: Rate limited, waiting \(delay)s before retry \(attempt)/\(maxRetries)")
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    continue
                }
                
                // For other errors, retry with exponential backoff
                if attempt < maxRetries {
                    let delay = pow(2.0, Double(attempt))
                    print("⚠️ StravaAPIService: Request failed, retrying in \(delay)s (attempt \(attempt)/\(maxRetries))")
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                }
            }
        }
        
        throw lastError ?? StravaError.requestFailed
    }
}

// MARK: - Strava Errors

enum StravaError: LocalizedError {
    case invalidURL
    case requestFailed
    case httpError(Int)
    case decodingError
    case notAuthenticated
    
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
        case .notAuthenticated:
            return "Not authenticated with Strava"
        }
    }
}




