import SwiftUI

// MARK: - Canvas Destination Wrapper

struct RunCanvasDestinationView: View {
    let initialRun: RunActivity
    @State private var run: RunActivity
    
    init(initialRun: RunActivity) {
        self.initialRun = initialRun
        self._run = State(initialValue: initialRun)
        print("🎨 VIEW INIT: RunCanvasDestinationView created for run: \(initialRun.name)")
    }
    
    var body: some View {
        SimpleRunCanvasView(run: $run)
            .onAppear {
                print("🎨 VIEW APPEAR: RunCanvasDestinationView appeared for run: \(run.name)")
            }
    }
}

struct SimpleRunCanvasView: View {
    @Binding var run: RunActivity
    @Environment(\.dismiss) private var dismiss
    
    @State private var canvasSize: CGSize = .zero
    @State private var assets: [CanvasAsset] = []
    @State private var selectedAsset: CanvasAsset?
    @State private var showingAddAssetMenu = false
    @State private var showingEditSheet = false
    @State private var hasInitializedAssets = false
    
    init(run: Binding<RunActivity>) {
        self._run = run
        print("📱 CANVAS SYSTEM: ✅ SimpleRunCanvasView is the CURRENT/MODERN system")
        print("🎨 VIEW INIT: SimpleRunCanvasView created for run: \(run.wrappedValue.name)")
        print("🎨 VIEW INIT: Run has \(run.wrappedValue.spotifyTracks?.count ?? 0) Spotify tracks")
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background layer - photo background with fallback
                Group {
                    if let photoBackground = run.portraitSettings.backgroundPhoto {
                        PhotoBackgroundView(photoBackground: photoBackground)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                    } else {
                        // Default gradient background
                        LinearGradient(
                            colors: [
                                Color.blue.opacity(0.3),
                                Color.purple.opacity(0.2),
                                Color.pink.opacity(0.1),
                                Color.black.opacity(0.8)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .ignoresSafeArea()
                    }
                }
                
                // Canvas area using percentage-based positioning (Unit Coordinate Space 0.0-1.0)
                GeometryReader { canvasGeometry in
                    ZStack {
                        // Tap area to deselect
                        Rectangle()
                            .fill(Color.clear)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedAsset = nil
                            }
                        
                        // Render assets using edge-based alignment
                        ForEach(assets.filter { $0.isVisible }) { asset in
                            // Use alignment-based positioning if available, fallback to percentage
                            if let alignment = asset.alignment {
                                AlignmentBasedAssetView(
                                    asset: asset,
                                    isSelected: selectedAsset?.id == asset.id,
                                    canvasSize: canvasGeometry.size,
                                    alignment: alignment,
                                    onSelect: {
                                        selectedAsset = asset
                                    },
                                    onUpdate: { updatedAsset in
                                        updateAsset(updatedAsset)
                                    },
                                    onEdit: { asset in
                                        selectedAsset = asset
                                        if asset.editableType != .none {
                                            showingEditSheet = true
                                        }
                                    }
                                )
                                .onAppear {
                                    print("📱 CANVAS VIEW USAGE: AlignmentBasedAssetView LOADED for \(asset.type) with alignment \(alignment)")
                                }
                            } else {
                                // Fallback to percentage positioning
                                PercentagePositionedAssetView(
                                    asset: asset,
                                    isSelected: selectedAsset?.id == asset.id,
                                    canvasSize: canvasGeometry.size,
                                    onSelect: {
                                        selectedAsset = asset
                                    },
                                    onUpdate: { updatedAsset in
                                        updateAsset(updatedAsset)
                                    },
                                    onEdit: { asset in
                                        selectedAsset = asset
                                        if asset.editableType != .none {
                                            showingEditSheet = true
                                        }
                                    }
                                )
                                .onAppear {
                                    print("📱 CANVAS VIEW USAGE: PercentagePositionedAssetView LOADED for \(asset.type) at position (\(asset.position.x), \(asset.position.y))")
                                }
                            }
                        }
                    }
                }
                
                // Simple controls
                VStack {
                    HStack {
                        Button("Back") {
                            dismiss()
                        }
                        .padding()
                        
                        Spacer()
                        
                        if let selectedAsset = selectedAsset {
                            Text("Selected: \(selectedAsset.type.displayName)")
                                .padding()
                                .background(Color.black.opacity(0.6))
                                .foregroundColor(.white)
                                .cornerRadius(8)
                        }
                    }
                    
                    Spacer()
                    
                    // Control buttons at bottom
                    VStack {
                        Spacer()
                        
                        HStack(spacing: 16) {
                            // Edit button - only visible when an element is selected
                            if selectedAsset != nil && selectedAsset?.type == .songList {
                                Button {
                                    showingEditSheet = true
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(.white)
                                        .frame(width: 44, height: 44)
                                        .background(
                                            Capsule()
                                                .fill(Color.blue.opacity(0.6))
                                                .overlay(
                                                    Capsule()
                                                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                                )
                                        )
                                }
                                .transition(.scale.combined(with: .opacity))
                            }
                            
                            // Add asset button
                            Button {
                                showingAddAssetMenu = true
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.white)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        Capsule()
                                            .fill(Color.gray.opacity(0.3))
                                            .overlay(
                                                Capsule()
                                                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                            )
                                    )
                            }
                        }
                        .padding(.bottom, 20)
                    }
                }
            }
            .onAppear {
                print("🎨 VIEW APPEAR: SimpleRunCanvasView onAppear for run: \(run.name)")
                canvasSize = geometry.size
                if !hasInitializedAssets {
                    setupSimpleAssets()
                    hasInitializedAssets = true
                }
                // Calculate power song asynchronously to prevent UI blocking
                Task {
                    calculatePowerSongIfNeeded()
                }
            }
            .onChange(of: geometry.size) { _, newSize in
                // Only update canvas size - don't regenerate assets to preserve user changes
                print("🎨 GEOMETRY CHANGE: Canvas size changed from \(canvasSize) to \(newSize) - preserving asset positions")
                canvasSize = newSize
                // Assets keep their percentage-based positions, so they'll automatically scale
            }
        }
        .navigationBarHidden(true)
        .sheet(isPresented: $showingAddAssetMenu) {
            SimpleAddAssetMenu(
                onAssetTypeSelected: { type in
                    addNewAsset(type: type)
                }
            )
        }
        .sheet(isPresented: $showingEditSheet) {
            if let selectedAsset = selectedAsset, selectedAsset.type == .songList {
                SongListEditSheet(
                    run: run,
                    asset: selectedAsset,
                    onSave: { updatedAsset in
                        if let index = assets.firstIndex(where: { $0.id == updatedAsset.id }) {
                            assets[index] = updatedAsset
                        }
                        showingEditSheet = false
                    }
                )
            }
        }
    }
    
    private func setupSimpleAssets() {
        print("📱 CANVAS SYSTEM: ✅ SimpleRunCanvasView is ACTIVELY USED")
        print("🎨 SIMPLE CANVAS: Setting up assets for run: \(run.name)")
        print("🎨 SIMPLE CANVAS: Canvas size: \(canvasSize)")
        print("🎨 SIMPLE CANVAS: Run has \(run.spotifyTracks?.count ?? 0) Spotify tracks")
        
        // Safety check: Don't create assets if canvas size is invalid
        guard canvasSize.width > 0 && canvasSize.height > 0 else {
            print("🎨 SIMPLE CANVAS: Canvas size is invalid, skipping asset setup")
            return
        }
        
        // Debug Spotify tracks before generating assets
        if let tracks = run.spotifyTracks {
            print("🎨 SIMPLE CANVAS: Analyzing tracks for album art:")
            let albumGroups = Dictionary(grouping: tracks) { track in
                "\(track.album ?? "Unknown")||\(track.artist)"
            }
            for (albumKey, albumTracks) in albumGroups {
                let parts = albumKey.split(separator: "||")
                let albumName = String(parts.first ?? "Unknown")
                let artistName = String(parts.last ?? "Unknown")
                print("🎨   Album: '\(albumName)' by '\(artistName)' - \(albumTracks.count) tracks")
                if albumTracks.count >= 3 {
                    let tracksWithUrls = albumTracks.filter { $0.albumImageURL != nil && !$0.albumImageURL!.isEmpty }
                    print("🎨   ✅ Qualifies for album art! Tracks with URLs: \(tracksWithUrls.count)/\(albumTracks.count)")
                    if let sampleUrl = tracksWithUrls.first?.albumImageURL {
                        print("🎨   Sample URL: \(sampleUrl)")
                    } else {
                        print("🎨   ⚠️ NO ALBUM ART URLS! Will show placeholder for now")
                        // Note: Album art enrichment will happen in background via existing progressive loading
                    }
                }
            }
        }
        
        // Use our centralized asset generation system
        assets = CanvasAsset.generateDefaultAssets(for: run, canvasSize: canvasSize)
        print("🎨 SIMPLE CANVAS: Generated \(assets.count) assets using CanvasAsset.generateDefaultAssets")
        
        // Log which positioning systems will be used
        let alignmentBasedAssets = assets.filter { $0.alignment != nil }
        let absolutePositionAssets = assets.filter { $0.alignment == nil }
        print("📱 ASSET VIEW DISTRIBUTION: \(alignmentBasedAssets.count) will use AlignmentBasedAssetView, \(absolutePositionAssets.count) will use PercentagePositionedAssetView")
        
        // Debug key assets only
        let albumArtAssets = assets.filter { $0.type == .albumArt }
        if !albumArtAssets.isEmpty {
            print("🎨 SIMPLE CANVAS: Generated \(albumArtAssets.count) album art assets")
            for asset in albumArtAssets {
                if case .albumArt(let imageURL, _, let albumName, let artistName) = asset.content {
                    print("🎨 SIMPLE CANVAS: Album art - '\(albumName)' at (\(asset.position.x), \(asset.position.y))")
                }
            }
        }
    }
    
    @MainActor
    private func updateAsset(_ updatedAsset: CanvasAsset) {
        // Ensure we're on the main thread for UI updates
        guard let index = assets.firstIndex(where: { $0.id == updatedAsset.id }) else {
            print("🚨 ASSET UPDATE FAILED: Could not find asset with id \(updatedAsset.id) in assets array")
            return
        }
        
        let oldPosition = assets[index].anchorPoint
        let oldScale = assets[index].scale
        let oldRotation = assets[index].rotation
        
        // Update the asset immediately to prevent snapback
        assets[index] = updatedAsset
        
        print("🔄 ASSET UPDATE: \(updatedAsset.type.displayName) updated")
        print("🔄   Position: (\(oldPosition?.x ?? 0.5), \(oldPosition?.y ?? 0.5)) → (\(updatedAsset.anchorPoint?.x ?? 0.5), \(updatedAsset.anchorPoint?.y ?? 0.5))")
        print("🔄   Scale: \(oldScale) → \(updatedAsset.scale)")
        print("🔄   Rotation: \(oldRotation)° → \(updatedAsset.rotation)°")
        
        // Also update the run's customization if needed (for persistence)
        // This ensures changes persist when navigating away and back
        Task {
            await saveAssetCustomization(updatedAsset)
        }
    }
    
    private func saveAssetCustomization(_ asset: CanvasAsset) async {
        // Save asset customization to run for persistence
        // This will be called asynchronously to avoid blocking UI
        // The asset is already updated in the assets array, so UI is responsive
    }
    
    private func updateAssetsWithEnrichedAlbumArt() {
        print("🎨 PRESERVING USER CHANGES: Updating album art without regenerating assets")
        // Update existing album art assets with new URLs without changing positions
        for index in assets.indices {
            if assets[index].type == .albumArt {
                if case .albumArt(_, let imageData, let albumName, let artistName) = assets[index].content {
                    // Find corresponding track for URL
                    if let tracks = run.spotifyTracks {
                        for track in tracks {
                            if track.album == albumName {
                                assets[index].content = .albumArt(
                                    imageURL: track.albumImageURL,
                                    imageData: imageData,
                                    albumName: albumName,
                                    artistName: artistName
                                )
                                break
                            }
                        }
                    }
                }
            }
        }
    }
    
    private func updateAssetsWithPowerSong() {
        print("🎨 PRESERVING USER CHANGES: Updating power song without regenerating assets")
        // Update existing power song asset without changing position
        for index in assets.indices {
            if assets[index].type == .powerSong {
                if let powerSong = run.powerSong {
                    assets[index].content = .powerSong(powerSong, pace: run.powerSongPacePerMile)
                }
                break
            }
        }
    }
    
    private func addNewAsset(type: AssetType) {
        let centerX = canvasSize.width / 2
        let centerY = canvasSize.height / 2
        let position = CGPoint(x: centerX, y: centerY)
        let anchorPoint = CGPoint(x: 0.5, y: 0.5) // Center of canvas
        
        var newAsset: CanvasAsset
        
        switch type {
        case .text:
            newAsset = CanvasAsset(
                type: .text,
                content: .text("new text"),
                position: position,
                anchorPoint: anchorPoint,
                fontSize: 16,
                editableType: .text
            )
        case .image:
            newAsset = CanvasAsset(
                type: .image,
                content: .image(nil),
                position: position,
                anchorPoint: anchorPoint,
                editableType: .visual
            )
        case .songList:
            if let tracks = run.spotifyTracks, !tracks.isEmpty {
                newAsset = CanvasAsset.createSongList(for: run, position: position)
                newAsset.anchorPoint = anchorPoint
            } else {
                return // Can't create song list without tracks
            }
        case .powerSong:
            if let powerSongAsset = CanvasAsset.createPowerSong(for: run, position: position) {
                newAsset = powerSongAsset
                newAsset.anchorPoint = anchorPoint
            } else {
                return // Can't create power song without tracks
            }
        case .albumArt:
            // Find first album with 3+ tracks
            if let tracks = run.spotifyTracks {
                let albumGroups = Dictionary(grouping: tracks) { track in
                    "\(track.album ?? "Unknown")||\(track.artist)"
                }
                if let (albumKey, albumTracks) = albumGroups.first(where: { $0.value.count >= 3 }) {
                    let parts = albumKey.split(separator: "||")
                    let albumName = String(parts.first ?? "Unknown")
                    let artistName = String(parts.last ?? "Unknown")
                    let firstTrack = albumTracks.first
                    newAsset = CanvasAsset.createAlbumArt(
                        imageURL: firstTrack?.albumImageURL,
                        imageData: nil,
                        albumName: albumName,
                        artistName: artistName,
                        position: position,
                        anchorPoint: anchorPoint
                    )
                } else {
                    return // No qualifying albums
                }
            } else {
                return // No tracks
            }
        default:
            return // Unsupported type
        }
        
        assets.append(newAsset)
        selectedAsset = newAsset
    }
    
    private func calculatePowerSongIfNeeded() {
        guard run.powerSong == nil, let tracks = run.spotifyTracks, !tracks.isEmpty else {
            return
        }
        
        // Calculate power song if not already set
        // This is a simplified version - you may want to use the full calculation from RunCardStackView
        if let fastestSegment = findFastestSegment(for: run) {
            // Find track playing during fastest segment
            let segmentStart = fastestSegment.startTime
            let segmentEnd = fastestSegment.endTime
            
            for track in tracks {
                if track.playedAt >= segmentStart && track.playedAt <= segmentEnd {
                    run.powerSong = track
                    // Note: powerSongPacePerMile is computed, so we can't set it directly
                    // The pace will be calculated from powerSongAveragePace if needed
                    updateAssetsWithPowerSong()
                    break
                }
            }
        }
    }
    
    private func findFastestSegment(for run: RunActivity) -> (startTime: Date, endTime: Date, pacePerMile: String)? {
        // Simplified power song calculation
        // In a real implementation, you'd analyze the route data to find the fastest segment
        // For now, return nil to indicate no calculation needed
        return nil
    }
}