import Foundation
import SwiftUI
import Combine
import os.log

@MainActor
class RunCardStackViewModel: ObservableObject {
    private let logger = Logger(subsystem: "com.charliekubal.runmusic", category: "RunCardStackViewModel")
    
    // MARK: - Dependencies (Protocol-based for testability)
    private let stravaService: any StravaServiceProtocol
    private let spotifyService: any SpotifyServiceProtocol
    private let firestoreService: any FirestoreServiceProtocol
    
    // MARK: - Published State
    @Published var runs: [RunActivity] = []
    @Published var swipedRuns: [RunActivity] = []
    @Published var isLoading = false
    @Published var isLoadingMore = false
    @Published var errorMessage: String?
    @Published var showingRateLimitAlert = false
    @Published var rateLimitRetryAfter: Int?
    @Published var isUsingCachedData = false
    @Published var currentPage = 1
    @Published var hasMoreRuns = true
    @Published var isApproachingEnd = false
    @Published var userUsername: String?
    
    // MARK: - Private State
    private var refreshTimer: Timer?
    
    // MARK: - Initialization
    
    init(
        stravaService: any StravaServiceProtocol = StravaService.shared,
        spotifyService: any SpotifyServiceProtocol = SpotifyService.shared,
        firestoreService: any FirestoreServiceProtocol = FirestoreService.shared
    ) {
        self.stravaService = stravaService
        self.spotifyService = spotifyService
        self.firestoreService = firestoreService
    }
    
    // MARK: - Public Methods
    
    func loadRuns(isRefresh: Bool = false) async {
        logger.info("Starting to load runs (refresh: \(isRefresh))")
        
        if isRefresh {
            currentPage = 1
            hasMoreRuns = true
            isLoading = true
        } else {
            isLoading = true
        }
        errorMessage = nil
        
        await loadRunsForPage(page: 1, isRefresh: isRefresh, initialLoadLimit: 10)
    }
    
    func loadMoreRuns() async {
        guard !isLoadingMore && hasMoreRuns else { return }
        
        isLoadingMore = true
        currentPage += 1
        
        await loadRunsForPage(page: currentPage, isRefresh: false, initialLoadLimit: nil)
    }
    
    func refreshRuns() async {
        await loadRuns(isRefresh: true)
    }
    
    func swipeRun(_ run: RunActivity) {
        // Remove from main array and add to swiped
        if let index = runs.firstIndex(where: { $0.id == run.id }) {
            runs.remove(at: index)
            swipedRuns.append(run)
            logger.info("Swiped run: \(run.name)")
        }
    }
    
    func restoreSwipedRun() {
        guard let restoredRun = swipedRuns.popLast() else { return }
        runs.insert(restoredRun, at: 0)
        logger.info("Restored run: \(restoredRun.name)")
    }
    
    func scrollToTop() {
        // Reset pagination state
        currentPage = 1
        hasMoreRuns = true
        
        // Restore all swiped runs back to the main stack
        if !swipedRuns.isEmpty {
            runs = swipedRuns + runs
            swipedRuns.removeAll()
        }
        
        // Refresh data
        Task {
            await loadRuns(isRefresh: true)
        }
    }
    
    func loadSpotifyDataForRun(runId: String) async {
        // Find the run in our array
        guard let runIndex = runs.firstIndex(where: { $0.id == runId }) else { return }
        let run = runs[runIndex]
        
        // Skip if already has Spotify data
        guard run.spotifyTracks == nil || run.spotifyTracks?.isEmpty == true else { return }
        
        logger.info("🎵 Loading Spotify data for: \(run.name)")
        
        let endTime = run.date.addingTimeInterval(run.elapsedTime)
        let runAge = Date().timeIntervalSince(run.date)
        let isRecentRun = runAge < 24 * 60 * 60 // Within 24 hours
        
        var tracks: [SpotifyTrack] = []
        
        // CRITICAL FIX: For recent runs, try Spotify API FIRST (most reliable for new runs)
        // Then fall back to Firebase imported history
        if isRecentRun && spotifyService.isAuthenticated {
            logger.info("🌐 RECENT RUN: Trying Spotify 'recently played' API first (most reliable for new runs)")
            do {
                // Use fetchRecentlyPlayed which supports time range queries
                let recentTracks = try await spotifyService.fetchRecentlyPlayed(
                    startTime: run.date,
                    endTime: endTime
                )
                
                tracks = recentTracks
                logger.info("🌐 Found \(tracks.count) tracks from Spotify API for recent run")
                
                // If API didn't return tracks, fall back to Firebase
                if tracks.isEmpty {
                    logger.info("📦 API returned no tracks, falling back to Firebase imported history")
                    tracks = await spotifyService.fetchImportedTracksForTimeRange(
                        startTime: run.date,
                        endTime: endTime
                    )
                }
            } catch {
                logger.error("❌ Failed to fetch from Spotify API, falling back to Firebase: \(error)")
                // Fall back to Firebase on error
                tracks = await spotifyService.fetchImportedTracksForTimeRange(
                    startTime: run.date,
                    endTime: endTime
                )
            }
        } else {
            // For older runs, check Firebase first (imported history)
            logger.info("📦 OLDER RUN: Checking Firebase imported history first")
            tracks = await spotifyService.fetchImportedTracksForTimeRange(
                startTime: run.date,
                endTime: endTime
            )
            
            // If no Firebase data and run is still somewhat recent (7 days), try API as fallback
            if tracks.isEmpty && spotifyService.isAuthenticated && runAge < 7 * 24 * 60 * 60 {
                logger.info("🌐 FALLBACK: No Firebase data, trying Spotify API for run within 7 days")
                do {
                    let recentTracks = try await spotifyService.fetchRecentTracks(limit: 50)
                // CRITICAL TIMEZONE FIX: Use timeIntervalSince1970 for reliable UTC comparison
                // Add 5-minute buffer to account for timezone drift, clock sync issues
                let buffer: TimeInterval = 5 * 60 // 5 minutes
                let runStartUTC = run.date.timeIntervalSince1970
                let runEndUTC = endTime.timeIntervalSince1970
                
                tracks = recentTracks.filter { track in
                    let trackTimeUTC = track.playedAt.timeIntervalSince1970
                    // Add buffer to account for timezone/clock issues
                    let isInRange = (trackTimeUTC >= runStartUTC - buffer) && (trackTimeUTC <= runEndUTC + buffer)
                    
                    if !isInRange {
                        logger.info("⏰ TIMEZONE DEBUG: Track '\(track.name)' excluded")
                        logger.info("  - Run start (UTC): \(run.date)")
                        logger.info("  - Run end (UTC): \(endTime)")
                        logger.info("  - Track time (UTC): \(track.playedAt)")
                        logger.info("  - Time diff from start: \(trackTimeUTC - runStartUTC)s")
                        logger.info("  - Time diff from end: \(trackTimeUTC - runEndUTC)s")
                    }
                    
                    return isInRange
                }
                    logger.info("🌐 Found \(tracks.count) tracks from API fallback")
                } catch {
                    logger.error("❌ Fallback API fetch failed: \(error)")
                }
            }
        }
        
        // CRITICAL: Save tracks to Firebase immediately after fetching (for that specific run)
        if !tracks.isEmpty {
            logger.info("💾 SAVING: Storing \(tracks.count) tracks to Firebase for run '\(run.name)'")
            Task.detached(priority: .background) {
                await self.spotifyService.storeImportedTracks(tracks)
                await MainActor.run {
                    self.logger.info("✅ SAVED: Tracks stored to Firebase for future use")
                }
            }
        }
        
        // Update run with tracks
        if let mainIndex = runs.firstIndex(where: { $0.id == runId }) {
            var updatedRun = runs[mainIndex]
            
            // Only update if we have more tracks than before
            let existingTrackCount = updatedRun.spotifyTracks?.count ?? 0
            if tracks.count >= existingTrackCount {
                updatedRun.spotifyTracks = tracks
                runs[mainIndex] = updatedRun
                logger.info("🎵 Updated run '\(run.name)' with \(tracks.count) tracks")
            }
        }
    }
    
    func loadUserProfile(userId: String) async {
        do {
            if let profile = try await firestoreService.getUserProfile(userId: userId) {
                userUsername = profile.username
            }
        } catch {
            logger.error("Failed to load user profile: \(error)")
        }
    }
    
    // MARK: - Private Methods
    
    private func loadRunsForPage(page: Int, isRefresh: Bool, initialLoadLimit: Int? = nil) async {
        Task {
            var runActivities: [RunActivity] = []
            
            do {
                // Use RunCacheService for intelligent caching with Firebase
                logger.info("🔄 Using RunCacheService for cached/fresh run data (refresh: \(isRefresh))")
                // TODO: Make RunCacheService protocol-based for better testability
                // For now, we need to cast to concrete type
                guard let concreteStravaService = stravaService as? StravaService else {
                    throw NSError(domain: "RunCardStackViewModel", code: 1, userInfo: [NSLocalizedDescriptionKey: "StravaService type mismatch"])
                }
                
                let cachedRuns = try await RunCacheService.shared.getCachedRunsOrFetch(
                    stravaService: concreteStravaService,
                    page: page,
                    perPage: initialLoadLimit ?? 10,
                    maxCacheAge: isRefresh ? 0 : 2 * 60 * 60
                )
                runActivities = Array(cachedRuns.prefix(initialLoadLimit ?? 10))
                logger.info("🏃 Loaded \(runActivities.count) runs via RunCacheService")
                
                // CRITICAL FIX: Load Spotify tracks for ALL runs, not just first 3
                // This ensures users never see blank music on any run
                if page == 1 {
                    logger.info("🎵 Loading Spotify tracks for ALL runs (ensuring no blank music)")
                    
                    // Load tracks for all runs, but prioritize first 10 for faster initial display
                    let priorityLimit = min(10, runActivities.count)
                    let remainingRuns = runActivities.count > priorityLimit ? Array(runActivities[priorityLimit...]) : []
                    
                    // Load priority runs first (first 10)
                    for i in 0..<priorityLimit {
                        let existingTrackCount = runActivities[i].spotifyTracks?.count ?? 0
                        if existingTrackCount > 0 {
                            logger.info("🎵 CACHED: Run '\(runActivities[i].name)' already has \(existingTrackCount) tracks from cache")
                            continue
                        }
                        
                        // Load Spotify tracks for this run
                        let endTime = runActivities[i].date.addingTimeInterval(runActivities[i].elapsedTime)
                        var tracks = await spotifyService.fetchImportedTracksForTimeRange(
                            startTime: runActivities[i].date,
                            endTime: endTime
                        )
                        
                        // CRITICAL FIX: For recent runs, try API FIRST, then Firebase
                        let runAge = Date().timeIntervalSince(runActivities[i].date)
                        let isRecentRun = runAge < 24 * 60 * 60 // Within 24 hours
                        
                        if isRecentRun && spotifyService.isAuthenticated {
                            logger.info("🌐 RECENT RUN: Trying Spotify API first for '\(runActivities[i].name)'")
                            do {
                                // Use fetchRecentlyPlayed which supports time range
                                let apiTracks = try await spotifyService.fetchRecentlyPlayed(
                                    startTime: runActivities[i].date,
                                    endTime: endTime
                                )
                                
                                if !apiTracks.isEmpty {
                                    tracks = apiTracks
                                    logger.info("🌐 Found \(tracks.count) tracks from Spotify API")
                                    
                                    // Save to Firebase immediately
                                    Task.detached(priority: .background) {
                                        await self.spotifyService.storeImportedTracks(tracks)
                                    }
                                } else {
                                    // API returned empty, fall back to Firebase
                                    logger.info("📦 API empty, falling back to Firebase")
                                    tracks = await spotifyService.fetchImportedTracksForTimeRange(
                                        startTime: runActivities[i].date,
                                        endTime: endTime
                                    )
                                }
                            } catch {
                                logger.error("❌ API fetch failed, falling back to Firebase: \(error)")
                                tracks = await spotifyService.fetchImportedTracksForTimeRange(
                                    startTime: runActivities[i].date,
                                    endTime: endTime
                                )
                            }
                        } else {
                            // Older runs: Firebase first, API as fallback
                            if tracks.isEmpty && spotifyService.isAuthenticated && runAge < 7 * 24 * 60 * 60 {
                                logger.info("🌐 FALLBACK: No Firebase data, trying API for run within 7 days")
                                do {
                                    let recentTracks = try await spotifyService.fetchRecentTracks(limit: 50)
                                    // CRITICAL TIMEZONE FIX: Use timeIntervalSince1970 for reliable UTC comparison
                                    let buffer: TimeInterval = 5 * 60 // 5 minutes
                                    let runStartUTC = runActivities[i].date.timeIntervalSince1970
                                    let runEndUTC = endTime.timeIntervalSince1970
                                    
                                    tracks = recentTracks.filter { track in
                                        let trackTimeUTC = track.playedAt.timeIntervalSince1970
                                        // Add buffer to account for timezone/clock issues
                                        return (trackTimeUTC >= runStartUTC - buffer) && (trackTimeUTC <= runEndUTC + buffer)
                                    }
                                    
                                    if !tracks.isEmpty {
                                        logger.info("🌐 Found \(tracks.count) tracks from API fallback")
                                        // Save to Firebase
                                        Task.detached(priority: .background) {
                                            await self.spotifyService.storeImportedTracks(tracks)
                                        }
                                    }
                                } catch {
                                    logger.error("❌ Fallback API fetch failed: \(error)")
                                }
                            }
                        }
                        
                        if !tracks.isEmpty {
                            runActivities[i].spotifyTracks = tracks
                            logger.info("🎵 Loaded \(tracks.count) tracks for '\(runActivities[i].name)'")
                        } else {
                            logger.info("ℹ️ No tracks found for '\(runActivities[i].name)' (user may not have been listening)")
                        }
                    }
                    
                    // Load remaining runs in background (but still load them!)
                    if !remainingRuns.isEmpty {
                        logger.info("🎵 Loading Spotify tracks for remaining \(remainingRuns.count) runs in background")
                        Task.detached(priority: .utility) {
                            for (index, run) in remainingRuns.enumerated() {
                                // Small delay to avoid rate limiting
                                if index > 0 {
                                    try? await Task.sleep(nanoseconds: 200_000_000) // 0.2s between requests
                                }
                                
                                let endTime = run.date.addingTimeInterval(run.elapsedTime)
                                let tracks = await self.spotifyService.fetchImportedTracksForTimeRange(
                                    startTime: run.date,
                                    endTime: endTime
                                )
                                
                                if !tracks.isEmpty {
                                    await MainActor.run {
                                        if let runIndex = self.runs.firstIndex(where: { $0.id == run.id }) {
                                            var updatedRun = self.runs[runIndex]
                                            updatedRun.spotifyTracks = tracks
                                            self.runs[runIndex] = updatedRun
                                            self.logger.info("🎵 Background loaded \(tracks.count) tracks for '\(run.name)'")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                
                // Update state
                await MainActor.run {
                    if isRefresh || page == 1 {
                        self.runs = runActivities
                    } else {
                        self.runs.append(contentsOf: runActivities)
                    }
                    
                    // Check if we have more runs
                    self.hasMoreRuns = runActivities.count >= (initialLoadLimit ?? 10)
                    self.isLoading = false
                    self.isLoadingMore = false
                    self.isUsingCachedData = !isRefresh
                }
                
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isLoading = false
                    self.isLoadingMore = false
                    
                    // Handle rate limiting
                    if let stravaError = error as? StravaError,
                       case .rateLimited(let retryAfter) = stravaError {
                        self.showingRateLimitAlert = true
                        self.rateLimitRetryAfter = retryAfter
                    }
                }
                logger.error("Failed to load runs: \(error)")
            }
        }
    }
}
