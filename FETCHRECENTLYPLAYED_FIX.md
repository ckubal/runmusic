# fetchRecentlyPlayed Fix - EndTime Filtering & Timezone

## 🚨 Critical Bug Fixed

### The Problem
`fetchRecentlyPlayed()` was:
1. ✅ Taking `startTime` and `endTime` as parameters
2. ✅ Using `startTime` in API call (`after` parameter)
3. ❌ **NOT filtering by `endTime`** before returning
4. ❌ Using Date comparisons (affected by device timezone)

**Result**: Returned ALL tracks after startTime, including tracks played AFTER the run ended!

### The Fix

1. **Added endTime filtering** with timezone-aware comparison
2. **Used `timeIntervalSince1970`** for reliable UTC comparisons (not affected by device timezone)
3. **Added 5-minute buffer** to account for:
   - Timezone differences (Hawaii UTC-10 vs SF UTC-8)
   - Clock sync drift
   - API timestamp precision
4. **Added debug logging** to diagnose timezone issues

### Code Changes

**Before**:
```swift
// Returns ALL tracks after startTime, no endTime filtering!
return tracks.sorted { $0.playedAt < $1.playedAt }
```

**After**:
```swift
// Filter by endTime with timezone-aware comparison
let buffer: TimeInterval = 5 * 60 // 5 minutes
let startTimeUTC = startTime.timeIntervalSince1970
let endTimeUTC = endTime.timeIntervalSince1970

let filteredTracks = tracks.filter { track in
    let trackTimeUTC = track.playedAt.timeIntervalSince1970
    return (trackTimeUTC >= startTimeUTC - buffer) && (trackTimeUTC <= endTimeUTC + buffer)
}

return filteredTracks.sorted { $0.playedAt < $1.playedAt }
```

## 📊 Impact

**Before**:
- Run 2:00-3:00 PM
- API returns tracks 2:00-4:00 PM (includes post-run tracks)
- ❌ Wrong tracks included, or timezone mismatch excludes correct tracks

**After**:
- Run 2:00-3:00 PM
- API returns tracks 2:00-4:00 PM
- Filtered to 1:55-3:05 PM (with buffer)
- ✅ Only tracks during run (with buffer) included

## 🎯 Why This Matters

This fix ensures:
1. **No post-run tracks** included in results
2. **Timezone-safe comparisons** (Hawaii vs SF won't break)
3. **Buffer accounts for** clock drift and API precision
4. **Better debugging** with timezone-aware logs

---

**Status**: ✅ Fixed in `SpotifyService.fetchRecentlyPlayed()`

