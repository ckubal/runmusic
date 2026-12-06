# Refactor Progress Tracker

## ✅ Completed (Day 1)

### 1. Fixed State Management Issues
- ✅ Changed `@StateObject` → `@ObservedObject` for shared services in `RunCardStackView`
  - `stravaService`, `spotifyService`, `userPreferences` now correctly use `@ObservedObject`
  - This fixes the incorrect ownership pattern (singletons shouldn't be `@StateObject`)

### 2. Created Service Protocols
- ✅ Created `ServiceProtocols.swift` with:
  - `StravaServiceProtocol` - Strava API operations
  - `SpotifyServiceProtocol` - Spotify API operations  
  - `FirestoreServiceProtocol` - Firebase operations
- ✅ Added protocol conformance extensions for existing services
- ✅ Enables dependency injection and testing

### 3. Implemented RunCardStackViewModel
- ✅ Created `RunCardStackViewModel` with:
  - Dependency injection via protocols
  - Extracted business logic from view
  - Published state properties
  - Methods for loading runs, pagination, swipe gestures
- ✅ Follows MVVM pattern properly
- ✅ Testable architecture (can inject mock services)

## 📋 Next Steps

### Immediate (Day 2)
1. **Update RunCardStackView to use ViewModel**
   - Replace `@State` properties with ViewModel
   - Move business logic calls to ViewModel
   - Simplify view to UI-only

2. **Extract Banner Views**
   - Create separate view files for banners
   - Reduce `RunCardStackView` size

3. **Fix Remaining @StateObject Issues**
   - Search for other views using `@StateObject` with singletons
   - Fix them to use `@ObservedObject`

### Short Term (Days 3-5)
4. **Consolidate Authentication**
   - Merge `FirebaseAuthService` into `AuthViewModel`
   - Remove duplicate authentication logic

5. **Split Large Services**
   - Break down `SpotifyService` (2,038 lines)
   - Break down `StravaService` (1,005 lines)

## 📊 Metrics

### Before
- `RunCardStackView`: 3,115 lines
- Services: No protocols, hard-coded dependencies
- State Management: Incorrect `@StateObject` usage
- ViewModels: Empty placeholder

### After (So Far)
- `RunCardStackViewModel`: ~200 lines (business logic extracted)
- Service Protocols: Created, enabling DI
- State Management: Fixed in `RunCardStackView`
- ViewModels: Functional implementation

### Target
- `RunCardStackView`: <300 lines (UI only)
- Services: <500 lines each, protocol-based
- ViewModels: All major views have ViewModels
- Test Coverage: Unit tests for ViewModels

## 🎯 Timeline Update

**Original Estimate**: 8 weeks
**Revised Estimate**: 2-3 weeks of focused work

**Current Progress**: Day 1 complete ✅

---

Last Updated: 2025-01-XX

