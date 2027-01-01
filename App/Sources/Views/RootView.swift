import CameraCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    #endif

    var body: some View {
        @Bindable var model = model
        Group {
            if model.library.profiles.isEmpty {
                // First launch: setup is the whole screen, no empty shell.
                NavigationStack {
                    DiscoveryView(isFirstLaunch: true)
                        .toolbar {
                            ToolbarItem {
                                NavigationLink { SettingsView() } label: { Label("Settings", systemImage: "gearshape") }
                            }
                        }
                        .navigationDestination(for: AppModel.SidebarItem.self) { ItemView(item: $0) }
                }
            } else {
                #if os(iOS)
                if width == .compact { CompactRoot() } else { MainSplitView() }
                #else
                MainSplitView()
                #endif
            }
        }
        .task(id: scenePhase == .background) {
            if scenePhase != .background { await model.keepStatusCurrent() }
        }
        .sheet(isPresented: $model.isShowingAddConnection) {
            NavigationStack {
                ConnectionEditor(mode: model.library.profiles.isEmpty ? .firstLaunch(model.addConnectionDraft) : .add(model.addConnectionDraft))
            }
            #if os(macOS)
            .frame(minWidth: 520, minHeight: 600)
            #endif
        }
        .overlay(alignment: .bottom) {
            if let notice = model.library.startupNotice ?? model.loadError {
                Label(notice, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .padding(12)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .padding()
            }
        }
    }
}

/// What a selection or link opens.
struct ItemView: View {
    @Environment(AppModel.self) private var model
    let item: AppModel.SidebarItem

    var body: some View {
        switch item {
        case let .camera(id):
            if let camera = model.library.camera(id), camera.isArchive {
                RecordingsView(camera: camera).id(id)
            } else if let camera = model.library.camera(id) {
                CameraDetailView(camera: camera).id(id)
            } else {
                ContentUnavailableView("Camera Not Found", systemImage: "video.slash", description: Text("Its connection was removed, or the camera is no longer on it."))
            }
        case .connections: ConnectionsView()
        case .settings: SettingsView()
        case .allCameras: CameraGridView()
        }
    }
}

#if os(iOS)
/// iPhone and narrow windows: the cameras are the first screen.
private struct CompactRoot: View {
    @Environment(AppModel.self) private var model
    @State private var path: [AppModel.SidebarItem] = []

    var body: some View {
        NavigationStack(path: $path) {
            CameraGridView()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Settings", systemImage: "gearshape") { model.selection = .settings }
                            .accessibilityIdentifier("open.settings")
                    }
                }
                .navigationDestination(for: AppModel.SidebarItem.self) { ItemView(item: $0) }
        }
        .task {
            // A path set before the stack exists stays blank.
            try? await Task.sleep(for: .milliseconds(50))
            follow(model.selection)
        }
        .onChange(of: model.selection) { _, selection in follow(selection) }
        .onChange(of: path) { _, path in
            let item = path.last ?? .allCameras
            if item != model.selection ?? .allCameras { model.selection = item }
        }
    }

    private func follow(_ selection: AppModel.SidebarItem?) {
        let wanted: [AppModel.SidebarItem] = switch selection {
        case .camera, .settings: [selection!]
        case .connections: path == [.connections] ? path : [.settings, .connections]
        case .allCameras, nil: []
        }
        if path != wanted { path = wanted }
    }
}
#endif

struct MainSplitView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationSplitView {
            Sidebar()
                .navigationTitle("Camera Monitor")
                #if os(macOS)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260)
                #endif
        } detail: {
            NavigationStack {
                ItemView(item: model.selection ?? .allCameras)
                    .navigationDestination(for: AppModel.SidebarItem.self) { ItemView(item: $0) }
            }
            .id(model.selection ?? .allCameras)
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let cameras = model.library.orderedCameras
        let archives = cameras.filter(\.isArchive)
        let favorites = cameras.filter { !$0.isArchive && model.library.preferences(for: $0.id).isFavorite }
        let others = cameras.filter { !$0.isArchive && !model.library.preferences(for: $0.id).isFavorite }
        List(selection: $model.selection) {
            Label("All Cameras", systemImage: "square.grid.2x2")
                .tag(AppModel.SidebarItem.allCameras)
            if !favorites.isEmpty {
                Section("Favorites") { rows(favorites) }
            }
            if !others.isEmpty {
                Section("Cameras") { rows(others) }
            }
            if !archives.isEmpty {
                Section("Older Recordings") { rows(archives) }
            }
            Section {
                Label("Settings", systemImage: "gearshape")
                    .tag(AppModel.SidebarItem.settings)
                    .accessibilityIdentifier("open.settings")
            }
        }
        .refreshable { await model.refresh() }
    }

    private func rows(_ cameras: [CameraDescriptor]) -> some View {
        ForEach(cameras) { camera in
            CameraRow(camera: camera).tag(AppModel.SidebarItem.camera(camera.id))
        }
    }
}

struct CameraRow: View {
    @Environment(AppModel.self) private var model
    let camera: CameraDescriptor

    var body: some View {
        HStack {
            Label(model.library.displayName(camera), systemImage: camera.isArchive ? "film.stack" : "video")
            Spacer()
            if !camera.isArchive { StatusDot(status: camera.status) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct StatusDot: View {
    private let status: CameraStatus?

    init(status: CameraStatus?) { self.status = status?.current() }

    var body: some View {
        let state = status?.state ?? .unknown
        Image(systemName: state.symbol)
            .foregroundStyle(state.color)
            .help(status.map { "\($0.state.displayName), checked \($0.observedAt.relativeDescription)" } ?? "Not checked yet")
            .accessibilityLabel(state.displayName)
    }
}

struct ConnectionErrorRow: View {
    let error: ProviderError
    let lastSuccess: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(error.errorDescription ?? "It couldn’t be reached.", systemImage: error.cameraState.symbol)
                .foregroundStyle(error.cameraState.color)
            Text(lastSuccess.map { "Last worked \($0.relativeDescription)" } ?? "Never connected")
                .foregroundStyle(.secondary)
        }
        .font(.caption)
    }
}
