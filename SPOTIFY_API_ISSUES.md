# Spotify API Issues - 5 Minutes After Run

## 🚨 Critical Issues Found

### Issue 1: `fetchRecentlyPlayed` Doesn't Filter by EndTime
**Location**: `SpotifyService.fetchRecentlyPlayed()`

**Problem**: 
- The function only uses `after` parameter (startTime)
- It doesn't filter tracks that were played AFTER the run ended
- Returns ALL tracks after startTime, not just during the run

**Current Code**:
```swift
// Line 206-209: Only uses 'after', no 'before' or endTime filtering
components?.queryItems = [
    URLQueryItem(name: "limit", value: "50"),
    URLQueryItem(name: "after", value: "\(startTimestamp)")
]
// Returns all tracks, no endTime filtering in the function itself
return tracks.sorted { $0.playedAt < $1.playedAt }
```

**Fix Needed**: Filter tracks by endTime after fetching:
```swift
// Filter to only tracks within the run time window
let filteredTracks = tracks.filter { track in
    track.playedAt >= startTime && track.playedAt <= endTime
}
```

### Issue 2: `fetchRecentTracks` Has No Time Parameters
**Location**: `SpotifyService.fetchRecentTracks()`

**Problem**:
- Takes no time parameters at all
- Just fetches last 50 tracks
- If run happened more than 50 tracks ago, it will miss tracks
- All filtering happens in calling code

**Current Usage in RunCardStackView** (Line 1042):
```swift
let recentTracks = try await spotifyService.fetchRecentTracks(limit: 50)
tracks = recentTracks.filter { track in
    let trackTime = track.playedAt
    return trackTime >= runActivities[i].date && trackTime <= endTime
}
```

**Problem**: If the run's start time was more than 50 tracks ago, `fetchRecentTracks` won't return those tracks at all!

### Issue 3: Spotify API Limitation
**Spotify "recently played" API**:
- Only returns last ~50 tracks
- No pagination support
- If you listened to more than 50 tracks since the run started, earlier tracks are lost

**Example Scenario**:
1. Run starts at 2:00 PM
2. You listen to 60 tracks during the run
3. Run ends at 3:00 PM
4. You check app at 3:05 PM
5. API only returns tracks 11-60 (last 50), missing tracks 1-10

### Issue 4: Time Window Calculation
**Potential Issue**: The run's endTime might be calculated incorrectly, or tracks might have timestamps slightly outside the window due to:
- Clock drift
- API timestamp precision
- Timezone issues

## ✅ Recommended Fixes

### Fix 1: Add EndTime Filtering to `fetchRecentlyPlayed`
```swift
func fetchRecentlyPlayed(startTime: Date, endTime: Date) async throws -> [SpotifyTrack] {
    // ... existing code ...
    
    // CRITICAL FIX: Filter by endTime after fetching
    let filteredTracks = tracks.filter { track in
        track.playedAt >= startTime && track.playedAt <= endTime
    }
    
    return filteredTracks.sorted { $0.playedAt < $1.playedAt }
}
```

### Fix 2: Use `fetchRecentlyPlayed` Instead of `fetchRecentTracks`
**Current**: Uses `fetchRecentTracks` (no time params) + client-side filter
**Better**: Use `fetchRecentlyPlayed` (has time params) + proper endTime filtering

### Fix 3: Add Time Window Padding
Add small buffer (e.g., 5 minutes) to account for timing issues:
```swift
let paddedStartTime = startTime.addingTimeInterval(-5 * 60) // 5 min before
let paddedEndTime = endTime.addingTimeInterval(5 * 60) // 5 min after
```

### Fix 4: Better Error Handling & Logging
Add detailed logging to see:
- What tracks were returned from API
- What tracks were filtered out and why
- Time window calculations

## 🔍 Debugging Steps

To diagnose the 5-minute-after-run issue:

1. **Check logs** for:
   - "🎵 Found X Spotify tracks" (how many returned from API)
   - "⏰ Track excluded" (why tracks were filtered out)
   - Time window calculations

2. **Verify**:
   - Is the API being called? (check for "🌐 REAL-TIME FETCH" log)
   - Are tracks being returned? (check "🎵 Found X tracks")
   - Are tracks being filtered out incorrectly? (check "⏰ Track excluded" logs)

3. **Test**:
   - Run the app immediately after a run
   - Check console logs
   - See if API returns tracks but they're filtered out

---

**Priority**: 🔴 **CRITICAL** - This is why music doesn't show immediately after runs

