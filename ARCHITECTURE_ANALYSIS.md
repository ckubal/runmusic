# RunMusic Architecture Analysis & Refactor Plan

## 📋 Executive Summary

**RunMusic** is an iOS SwiftUI app that combines Strava running data with Spotify listening history to create shareable cards. The app is functional but has significant architectural issues that need addressing for production quality.

---

## 🏗️ Current Architecture & Main Features

### Core Features
1. **Strava Integration**: OAuth authentication, activity fetching, route visualization
2. **Spotify Integration**: OAuth authentication, recently played tracks, extended history import
3. **Run Cards**: Swipeable card interface for browsing runs
4. **Canvas System**: Customizable shareable cards with drag-and-drop assets
5. **Firebase Backend**: User profiles, token encryption, cross-device sync
6. **Background Sync**: Automated Spotify history sync via Cloud Functions
7. **Photo Management**: Background photo assignment from user's photo library

### Current Architecture Pattern
- **Hybrid Approach**: Mix of Singleton Services + ViewModels
- **State Management**: `@StateObject`, `@ObservedObject`, `@EnvironmentObject` used inconsistently
- **Service Layer**: Singleton services (`StravaService.shared`, `SpotifyService.shared`) handle both business logic and state
- **View Layer**: Views contain significant business logic and state management

### Key Components

#### Services (Singleton Pattern)
- `StravaService.shared` - Strava API integration, token management
- `SpotifyService.shared` - Spotify API integration, token management, history import
- `FirestoreService.shared` - Firebase operations
- `FirebaseAuthService.shared` - Legacy Firebase auth (being phased out)
- `PhotoService.shared` - Photo library management
- `UserPreferences.shared` - User settings
- `SpotifyBackgroundSync.shared` - Background sync coordination

#### ViewModels
- `AuthViewModel` - Authentication state (Google/Apple Sign-In)
- `RunCardStackViewModel` - **Empty file** (placeholder, not implemented)

#### Views
- `ContentView` - App entry point, routing logic
- `RunCardStackView` - **3,115 lines** - Main interface, card stack, data loading
- `RunCanvasDestinationView` - Canvas wrapper
- `SimpleRunCanvasView` - Canvas rendering (embedded in RunCardStackView.swift)
- `AuthenticationView` - Strava OAuth flow

---

## 🚨 Biggest Structural Issues & Code Smells

### 1. **Massive View Files** (Critical)
- **`RunCardStackView.swift`**: 3,115 lines
  - Contains card stack UI, data fetching, state management, business logic, banner logic
  - Violates Single Responsibility Principle
  - Difficult to test, maintain, and debug

### 2. **Inconsistent State Management** (Critical)
- Mix of `@StateObject` and `@ObservedObject` for same services
- Some views use `@StateObject` for singletons (incorrect - should be `@ObservedObject`)
- `RunCardStackView` creates `@StateObject` for shared singletons:
  ```swift
  @StateObject private var stravaService = StravaService.shared  // ❌ Wrong
  @StateObject private var spotifyService = SpotifyService.shared  // ❌ Wrong
  ```
- Should be:
  ```swift
  @ObservedObject var stravaService = StravaService.shared  // ✅ Correct
  ```

### 3. **Services Doing Too Much** (Critical)
- **StravaService** (1,005 lines): API calls, token management, Firebase sync, retry logic, error handling
- **SpotifyService** (2,038 lines): API calls, token management, history import, album art enrichment, Firebase sync
- Services are both data sources AND state managers
- No separation between business logic and presentation logic

### 4. **Duplicate Authentication Services** (High)
- `FirebaseAuthService` (legacy) and `AuthViewModel` (new) both exist
- `ContentView` injects both:
  ```swift
  @EnvironmentObject private var authViewModel: AuthViewModel
  @EnvironmentObject private var firebaseAuth: FirebaseAuthService // Legacy
  ```
- Confusing ownership and responsibility

### 5. **No Dependency Injection** (High)
- Hard-coded singleton access throughout:
  ```swift
  StravaService.shared
  SpotifyService.shared
  FirestoreService.shared
  ```
- Makes testing impossible
- Tight coupling between components

### 6. **Missing ViewModels** (High)
- `RunCardStackViewModel.swift` exists but is **empty**
- Views directly access services and manage state
- Business logic mixed into views
- No clear MVVM separation

### 7. **Tight Coupling** (Medium)
- Services directly reference each other
- Views directly call service methods
- No protocol-based abstractions
- Difficult to mock for testing

### 8. **Inconsistent Error Handling** (Medium)
- Some errors use `@Published var errorMessage`
- Others use print statements
- No unified error handling strategy
- User-facing errors inconsistent

### 9. **State Scattered Across Multiple Layers** (Medium)
- State in Views (`@State`)
- State in Services (`@Published`)
- State in ViewModels (`@Published`)
- No single source of truth
- Difficult to track state changes

### 10. **Large Service Files** (Medium)
- `SpotifyService.swift`: 2,038 lines
- `StravaService.swift`: 1,005 lines
- `AuthViewModel.swift`: 555 lines
- Should be broken into smaller, focused components

### 11. **No Clear Data Flow** (Medium)
- Unclear how data flows from Services → ViewModels → Views
- Some views fetch data directly
- Some use services as state containers
- Inconsistent patterns

### 12. **Hardcoded Configuration** (Low)
- API keys, client secrets in source code
- Should use configuration files or environment variables

---

## 🔧 Refactor Plan: Production-Quality MVVM Architecture

### Phase 1: Foundation (Days 1-3) ⚡ Quick Wins

#### 1.1 Create Proper ViewModels
**Goal**: Extract business logic from views into ViewModels

**Actions**:
- Implement `RunCardStackViewModel`:
  ```swift
  @MainActor
  class RunCardStackViewModel: ObservableObject {
      @Published var runs: [RunActivity] = []
      @Published var isLoading = false
      @Published var errorMessage: String?
      @Published var hasMoreRuns = true
      
      private let stravaService: StravaServiceProtocol
      private let spotifyService: SpotifyServiceProtocol
      private let firestoreService: FirestoreServiceProtocol
      
      init(
          stravaService: StravaServiceProtocol,
          spotifyService: SpotifyServiceProtocol,
          firestoreService: FirestoreServiceProtocol
      ) {
          self.stravaService = stravaService
          self.spotifyService = spotifyService
          self.firestoreService = firestoreService
      }
      
      func loadRuns(page: Int = 1) async { }
      func refreshRuns() async { }
      func loadMoreRuns() async { }
  }
  ```

- Create `RunCanvasViewModel` for canvas logic
- Create `AuthenticationViewModel` (consolidate FirebaseAuthService + AuthViewModel)

#### 1.2 Introduce Protocols for Services
**Goal**: Enable dependency injection and testing

**Actions**:
- Create service protocols:
  ```swift
  protocol StravaServiceProtocol {
      var isAuthenticated: Bool { get }
      var athlete: StravaAthlete? { get }
      func fetchActivities(page: Int, perPage: Int) async throws -> [StravaActivity]
      func fetchDetailedActivity(id: Int) async throws -> StravaDetailedActivity
  }
  
  protocol SpotifyServiceProtocol {
      var isAuthenticated: Bool { get }
      func fetchRecentlyPlayed(startTime: Date, endTime: Date) async throws -> [SpotifyTrack]
  }
  
  protocol FirestoreServiceProtocol {
      func getUserProfile(userId: String) async throws -> UserProfile?
      func saveRunCustomization(userId: String, runId: String, customization: RunCustomization) async throws
  }
  ```

- Make existing services conform to protocols
- Keep singletons for default initialization, but allow injection

#### 1.3 Fix State Management
**Goal**: Consistent use of property wrappers

**Actions**:
- Replace `@StateObject` with `@ObservedObject` for shared singletons
- Use `@StateObject` only for ViewModels owned by views
- Use `@EnvironmentObject` for app-wide state (AuthViewModel)

### Phase 2: Service Layer Refactoring (Days 4-7)

#### 2.1 Split Large Services
**Goal**: Single Responsibility Principle

**Actions**:
- Split `SpotifyService` into:
  - `SpotifyAuthService` - Authentication & token management
  - `SpotifyAPIService` - API calls
  - `SpotifyHistoryService` - History import & management
  - `SpotifyEnrichmentService` - Album art enrichment

- Split `StravaService` into:
  - `StravaAuthService` - Authentication & token management
  - `StravaAPIService` - API calls
  - `StravaDataService` - Data transformation

#### 2.2 Extract Token Management
**Goal**: Centralized token handling

**Actions**:
- Create `TokenManager` protocol and implementation
- Extract token refresh logic from services
- Unified token storage (Firebase + UserDefaults)

#### 2.3 Consolidate Authentication
**Goal**: Single authentication service

**Actions**:
- Merge `FirebaseAuthService` into `AuthViewModel`
- Remove duplicate authentication logic
- Single source of truth for auth state

### Phase 3: View Refactoring (Days 8-10)

#### 3.1 Break Down RunCardStackView
**Goal**: Smaller, focused views

**Actions**:
- Extract into separate views:
  - `RunCardStackView` (main container, ~200 lines)
  - `RunCardView` (individual card)
  - `CardStackHeaderView` (header)
  - `CardStackBannerView` (banners)
  - `CardStackLoadingView` (loading states)
  - `CardStackEmptyView` (empty states)

- Move business logic to `RunCardStackViewModel`

#### 3.2 Implement Proper Navigation
**Goal**: Clear navigation flow

**Actions**:
- Use `NavigationStack` consistently
- Extract navigation logic to ViewModels or Coordinator
- Remove deep-linking logic from views

#### 3.3 Extract Reusable Components
**Goal**: DRY principle

**Actions**:
- Create reusable banner components
- Extract common UI patterns
- Standardize loading/error states

### Phase 4: Data Layer (Days 11-12)

#### 4.1 Repository Pattern
**Goal**: Abstract data sources

**Actions**:
- Create `RunRepository`:
  ```swift
  protocol RunRepositoryProtocol {
      func fetchRuns(page: Int) async throws -> [RunActivity]
      func fetchRun(id: String) async throws -> RunActivity
      func saveRunCustomization(runId: String, customization: RunCustomization) async throws
  }
  
  class RunRepository: RunRepositoryProtocol {
      private let stravaService: StravaServiceProtocol
      private let spotifyService: SpotifyServiceProtocol
      private let firestoreService: FirestoreServiceProtocol
      
      // Combines data from multiple sources
      func fetchRuns(page: Int) async throws -> [RunActivity] {
          // Fetch from Strava
          // Match with Spotify
          // Load customizations from Firestore
          // Combine into RunActivity
      }
  }
  ```

#### 4.2 Error Handling Strategy
**Goal**: Unified error handling

**Actions**:
- Create `AppError` enum with user-friendly messages
- Implement error handling in ViewModels
- Consistent error presentation in views

### Phase 5: Testing & Quality (Days 13-14)

**Realistic Timeline: 2-3 weeks of focused work** (vs. 8 weeks originally estimated)

#### 5.1 Add Unit Tests
**Goal**: Testable architecture

**Actions**:
- Test ViewModels with mocked services
- Test service protocols with mock implementations
- Test data transformations

#### 5.2 Add Integration Tests
**Goal**: Test real flows

**Actions**:
- Test authentication flows
- Test data fetching and transformation
- Test navigation flows

#### 5.3 Code Quality
**Goal**: Production standards

**Actions**:
- Add SwiftLint configuration
- Document public APIs
- Add code comments for complex logic
- Remove debug print statements (use proper logging)

---

## 📐 Proposed Architecture Diagram

```
┌─────────────────────────────────────────────────────────┐
│                    App Layer                            │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐ │
│  │ ContentView  │  │ RunCardStack │  │ RunCanvas    │ │
│  │              │  │ View         │  │ View         │ │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘ │
│         │                 │                  │         │
└─────────┼─────────────────┼──────────────────┼─────────┘
          │                 │                  │
          ▼                 ▼                  ▼
┌─────────────────────────────────────────────────────────┐
│                  ViewModel Layer                         │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐ │
│  │ AuthViewModel│  │RunCardStack  │  │RunCanvas     │ │
│  │              │  │ViewModel     │  │ViewModel     │ │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘ │
│         │                 │                  │         │
└─────────┼─────────────────┼──────────────────┼─────────┘
          │                 │                  │
          ▼                 ▼                  ▼
┌─────────────────────────────────────────────────────────┐
│                  Repository Layer                        │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐ │
│  │ RunRepository│  │UserRepository│  │TokenRepository│ │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘ │
│         │                 │                  │         │
└─────────┼─────────────────┼──────────────────┼─────────┘
          │                 │                  │
          ▼                 ▼                  ▼
┌─────────────────────────────────────────────────────────┐
│                   Service Layer                          │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐ │
│  │StravaAPISvc  │  │SpotifyAPISvc │  │FirestoreSvc  │ │
│  │StravaAuthSvc │  │SpotifyAuthSvc│  │              │ │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘ │
│         │                 │                  │         │
└─────────┼─────────────────┼──────────────────┼─────────┘
          │                 │                  │
          ▼                 ▼                  ▼
┌─────────────────────────────────────────────────────────┐
│                    Data Sources                          │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐ │
│  │  Strava API  │  │ Spotify API  │  │   Firebase    │ │
│  └──────────────┘  └──────────────┘  └──────────────┘ │
└─────────────────────────────────────────────────────────┘
```

---

## 🎯 Key Principles for Refactoring

### 1. **Single Responsibility**
- Each class/struct has one reason to change
- Services handle API calls only
- ViewModels handle presentation logic only
- Views handle UI only

### 2. **Dependency Injection**
- All dependencies injected via initializers
- Use protocols for abstraction
- Enable testing with mocks

### 3. **Protocol-Oriented Programming**
- Services conform to protocols
- Easy to swap implementations
- Testable architecture

### 4. **Clear Data Flow**
- Views → ViewModels → Repositories → Services → APIs
- Unidirectional data flow
- Predictable state updates

### 5. **Idiomatic SwiftUI**
- Use `@StateObject` for ViewModels owned by views
- Use `@ObservedObject` for shared services
- Use `@EnvironmentObject` for app-wide state
- Leverage `@Published` for reactive updates

---

## 📝 Migration Strategy

### Incremental Refactoring
1. **Start with ViewModels**: Create ViewModels alongside existing code
2. **Gradually move logic**: Move business logic from views to ViewModels
3. **Introduce protocols**: Add protocols to services incrementally
4. **Update views**: Update views to use ViewModels
5. **Remove old code**: Clean up after migration is complete

### Backward Compatibility
- Keep existing services working during migration
- Use feature flags if needed
- Test thoroughly at each step

---

## ✅ Success Criteria

After refactoring, the codebase should have:

1. ✅ **ViewModels for all major views**
2. ✅ **Services under 500 lines each**
3. ✅ **Views under 300 lines each**
4. ✅ **Protocol-based services (testable)**
5. ✅ **Consistent state management**
6. ✅ **Clear separation of concerns**
7. ✅ **Unit tests for ViewModels**
8. ✅ **Integration tests for key flows**
9. ✅ **No singleton dependencies in ViewModels**
10. ✅ **Documented architecture**

---

## 🚀 Quick Wins (Can Start Immediately)

1. **Fix `@StateObject` usage**: Change to `@ObservedObject` for shared services
2. **Extract `RunCardStackViewModel`**: Move business logic from view
3. **Create service protocols**: Start with `StravaServiceProtocol`
4. **Split `RunCardStackView`**: Extract banner views first
5. **Consolidate authentication**: Merge `FirebaseAuthService` into `AuthViewModel`

---

## 📚 Recommended Reading

- [Apple's MVVM Guide](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app)
- [SwiftUI State Management](https://www.hackingwithswift.com/quick-start/swiftui/state-management-overview)
- [Protocol-Oriented Programming in Swift](https://developer.apple.com/videos/play/wwdc2015/408/)
- [Dependency Injection in Swift](https://www.swiftbysundell.com/articles/dependency-injection-in-swift/)

---

**Last Updated**: 2025-01-XX
**Status**: Analysis Complete - Ready for Refactoring

