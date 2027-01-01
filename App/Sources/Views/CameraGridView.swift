import CameraCore
import ImageIO
import SwiftUI

/// Every visible camera, favorites first. The first few play live (muted);
/// the others, and all of them on metered networks, show their last picture
/// with its age. Tap a camera to watch it.
struct CameraGridView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("liveGrid") private var liveGrid = true
    @AppStorage("liveGridOnMeteredNetworks") private var liveOnMetered = false
    @State private var network = LiveGrid()

    var body: some View {
        let all = model.library.orderedCameras
        let cameras = all.filter { !$0.isArchive }
        let archives = all.filter(\.isArchive)
        // On iPhone the list stays alive behind an open camera; one stream at a time.
        let isShown = model.selection == nil || model.selection == .allCameras
        let live = isShown && liveGrid && (liveOnMetered || !network.isMetered)
            ? Set(cameras.filter { $0.capabilities.liveView != nil && $0.capabilities.liveView != .localDevice && Self.worthPlaying($0) }.prefix(LiveGrid.limit).map(\.id)) : []
        ScrollView {
            VStack(spacing: 16) {
                ForEach(model.library.profiles.filter { model.library.states[$0.id]?.error != nil }) { ConnectionProblem(profile: $0) }
                if all.isEmpty {
                    empty
                } else {
                    LazyVGrid(columns: columns(cameras.count), spacing: 16) {
                        ForEach(cameras) { camera in
                            Button {
                                model.selection = .camera(camera.id)
                            } label: {
                                CameraTile(camera: camera, connection: model.library.profiles.count > 1 ? model.library.profile(camera.id.connectionID) : nil, isLive: live.contains(camera.id))
                            }
                            .buttonStyle(.plain)
                            .contextMenu { TileMenu(camera: camera) }
                            .accessibilityIdentifier("tile.\(model.library.displayName(camera))")
                        }
                    }
                    if !archives.isEmpty { olderRecordings(archives) }
                }
            }
            .padding()
        }
        .navigationTitle("Cameras")
        .refreshable { await model.refresh() }
        .toolbar {
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.refresh() } }
                    .keyboardShortcut("r")
            }
            ToolbarItem {
                Button("Add a Camera", systemImage: "plus") { isAdding = true }
                    .accessibilityIdentifier("cameras.add")
            }
        }
        .sheet(isPresented: $isAdding) { AddCameraSheet() }
    }

    private func olderRecordings(_ archives: [CameraDescriptor]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Older Recordings").font(.headline).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
            ForEach(archives) { camera in
                Button { model.selection = .camera(camera.id) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "film.stack").foregroundStyle(.tint).frame(minWidth: 28).accessibilityHidden(true)
                        Text(model.library.displayName(camera))
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 48)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu { TileMenu(camera: camera) }
                .accessibilityIdentifier("archive.\(model.library.displayName(camera))")
            }
        }
        .padding(.top, 8)
    }

    @State private var isAdding = false

    /// Known problems are shown as such instead of as an endless spinner.
    private static func worthPlaying(_ camera: CameraDescriptor) -> Bool {
        switch camera.status?.current().state {
        case .offline, .authenticationFailed, .disconnectedHardware, .blackImage: false
        default: true
        }
    }

    private func columns(_ count: Int) -> [GridItem] {
        count == 1 ? [GridItem(.flexible(maximum: 1000))] : [GridItem(.adaptive(minimum: 280, maximum: 640), spacing: 16)]
    }

    @ViewBuilder private var empty: some View {
        if model.library.states.values.contains(where: \.isRefreshing) {
            ProgressView("Looking for your cameras…").padding(.top, 80)
        } else if !model.library.hiddenCameras.isEmpty {
            ContentUnavailableView {
                Label("All Cameras Are Hidden", systemImage: "eye.slash")
            } description: {
                Text("Show them again in Settings.")
            } actions: {
                Button("Open Settings") { model.selection = .settings }.buttonStyle(.borderedProminent)
            }
        } else if model.library.states.values.contains(where: { $0.error == nil }) {
            ContentUnavailableView {
                Label("No Cameras Yet", systemImage: "video.badge.plus")
            } description: {
                Text("Your connection works, but it has no cameras. Add one there, or connect a camera directly.")
            } actions: {
                Button("Add a Camera") { isAdding = true }.buttonStyle(.borderedProminent)
            }
        }
    }
}

struct AddCameraSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            DiscoveryView()
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
        // The editor is its own sheet; it follows once this one is gone.
        .onChange(of: model.isShowingAddConnection) { _, showing in
            guard showing else { return }
            model.isShowingAddConnection = false
            dismiss()
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                model.isShowingAddConnection = true
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 600)
        #endif
    }
}

/// A server or camera that couldn't be reached, with the button that helps.
struct ConnectionProblem: View {
    @Environment(AppModel.self) private var model
    let profile: ConnectionProfile

    var body: some View {
        if let state = model.library.states[profile.id], let error = state.error {
            let signIn = error.cameraState == .authenticationFailed
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: error.cameraState.symbol).foregroundStyle(error.cameraState.color).font(.title3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(signIn ? "Sign in to \(profile.name) again" : "\(profile.name) can’t be reached").font(.headline)
                    Text(signIn ? "Its password or access was changed." : "Check that it is turned on and that this device is on the same network. Camera Monitor keeps trying.")
                        .foregroundStyle(.secondary)
                    HStack {
                        if !signIn { Button("Try Again") { Task { await model.library.refresh(profile.id) } }.disabled(state.isRefreshing) }
                        Button("Open Connections") { model.selection = .connections }
                    }
                    .buttonStyle(.bordered)
                }
                .font(.callout)
                Spacer(minLength: 0)
            }
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .contain)
        }
    }
}

struct TileMenu: View {
    @Environment(AppModel.self) private var model
    let camera: CameraDescriptor

    var body: some View {
        let preferences = model.library.preferences(for: camera.id)
        Button {
            var updated = preferences
            updated.isFavorite.toggle()
            model.library.setPreferences(updated, for: camera.id)
            model.reloadWidgets()
        } label: {
            Label(preferences.isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: preferences.isFavorite ? "star.slash" : "star")
        }
        Button {
            var updated = preferences
            updated.isHidden = true
            model.library.setPreferences(updated, for: camera.id)
            model.reloadWidgets()
        } label: {
            Label("Hide", systemImage: "eye.slash")
        }
    }
}

struct CameraTile: View {
    @Environment(AppModel.self) private var model
    let camera: CameraDescriptor
    let connection: ConnectionProfile?
    var isLive = false
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var thumbnail: CGImage?
    @State private var thumbnailDate: Date?

    var body: some View {
        let state = camera.status?.current().state ?? .unknown
        VStack(alignment: .leading, spacing: 8) {
            Color.black
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    if let thumbnail {
                        Image(decorative: thumbnail, scale: 1).resizable().aspectRatio(contentMode: .fill).opacity(isLive ? 0.5 : 1)
                    } else if !isLive {
                        Image(systemName: state == .online || state == .unknown ? "video" : state.symbol).font(.largeTitle).foregroundStyle(.white.opacity(0.7))
                    }
                }
                .overlay {
                    if isLive {
                        LivePlayerContainer(camera: camera, style: .tile).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if isLive, state == .online {
                        caption(Text("Live"))
                    } else if !isLive, let thumbnailDate {
                        caption(Text("Picture from \(thumbnailDate.relativeDescription)"))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            (textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.library.displayName(camera)).font(.headline)
                    if let connection, connection.name != model.library.displayName(camera) { Text(connection.name).font(.caption).foregroundStyle(.secondary) }
                }
                if model.library.preferences(for: camera.id).isFavorite {
                    Image(systemName: "star.fill").foregroundStyle(.yellow).font(.caption).accessibilityLabel("Favorite")
                }
                if !textSize.isAccessibilitySize { Spacer(minLength: 8) }
                HStack(spacing: 4) {
                    Image(systemName: state.symbol).foregroundStyle(state.color).accessibilityHidden(true)
                    Text(state.displayName).foregroundStyle(state == .online || state == .unknown ? .secondary : .primary)
                }
                .font(.subheadline)
            }
            .padding(.horizontal, 4)
        }
        .contentShape(Rectangle())
        .task(id: camera.id) { await refreshThumbnails() }
    }

    private func caption(_ text: Text) -> some View {
        text.font(.caption.weight(.medium)).padding(.horizontal, 8).padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule()).padding(8)
    }

    private func refreshThumbnails() async {
        let url = model.thumbnailURL(for: camera.id)
        if let data = try? Data(contentsOf: url) {
            thumbnail = Self.decode(data)
            thumbnailDate = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
        }
        guard camera.capabilities.snapshot.isSupported else { return }
        while !Task.isCancelled {
            if let provider = model.library.provider(for: camera.id.connectionID), let data = try? await provider.snapshot(for: camera.id), let image = Self.decode(data) {
                thumbnail = image
                thumbnailDate = Date()
                model.storeThumbnail(data, for: camera.id)
            }
            try? await Task.sleep(for: .seconds(60))
        }
    }

    static func decodeFull(_ data: Data) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceThumbnailMaxPixelSize: 640, kCGImageSourceCreateThumbnailFromImageAlways: true] as CFDictionary)
    }
}
