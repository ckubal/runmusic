Ò# Recent Run Music Loading Fix

## 🚨 Problem

Right after a run, no music shows up. A few days later, it does. This is because:

1. **Wrong order**: Checks Firebase first (empty for new runs), then API
2. **Too short window**: Only tries API for runs within 1 hour
3. **No immediate save**: Tracks aren't saved to Firebase for that specific run immediately

## ✅ Solution

### New Logic Flow:

**For Recent Runs (< 24 hours)**:
1. ✅ Try Spotify "recently played" API **FIRST** (most reliable for new runs)
2. ✅ If API fails/empty, fall back to Firebase imported history
3. ✅ **Save tracks to Firebase immediately** after fetching

**For Older Runs (> 24 hours)**:
1. ✅ Check Firebase imported history first
2. ✅ If empty and run < 7 days old, try API as fallback
3. ✅ Save to Firebase if found

### Key Changes:

1. **Extended window**: 1 hour → 24 hours for primary API check
2. **Reversed order**: API first for recent runs, Firebase second
3. **Immediate save**: Tracks saved to Firebase right after fetching (not in background task that might fail)
4. **Better error handling**: Falls back gracefully if API fails

## 📊 Expected Behavior

**Before Fix**:
- New run: ❌ No music (checks Firebase first, finds nothing, API window too short)
- After background sync: ✅ Music appears (days later)

**After Fix**:
- New run: ✅ Music shows immediately (API first, saves to Firebase)
- Future loads: ✅ Music loads from Firebase (already saved)

## 🔧 Implementation

Changes made in:
- `RunCardStackViewModel.loadSpotifyDataForRun()` - Progressive loading
- `RunCardStackViewModel.loadRunsForPage()` - Initial load

Both now:
1. Check if run is recent (< 24 hours)
2. Try API first for recent runs
3. Save to Firebase immediately
4. Fall back gracefully

---

**Status**: ✅ Fixed in ViewModel
**Next**: Update RunCardStackView to use ViewModel (or apply same fix there)

