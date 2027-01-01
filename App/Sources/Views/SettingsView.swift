import CameraCore
import Network
import SwiftUI

/// Everything that isn't watching cameras: where they come from, how the
/// list behaves, and information about the app.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("liveGrid") private var liveGrid = true
    @AppStorage("liveGridOnMeteredNetworks") private var liveOnMetered = false
    @AppStorage("showStreamDetails") private var showStreamDetails = false

    var body: some View {
        Form {
            Section("Cameras") {
                NavigationLink { DiscoveryView() } label: { Label("Add a Camera", systemImage: "plus.circle") }
                    .accessibilityIdentifier("settings.add")
                NavigationLink(value: AppModel.SidebarItem.connections) {
                    Label {
                        Text("Connections")
                        let broken = model.library.states.values.filter { $0.error != nil }.count
                        Text(broken > 0 ? "\(broken) need\(broken == 1 ? "s" : "") attention" : "Cameras and servers you added, and their passwords")
                            .foregroundStyle(broken > 0 ? .orange : .secondary)
                    } icon: { Image(systemName: "network") }
                }
                .accessibilityIdentifier("settings.connections")
                NavigationLink { CameraPiConnection() } label: { Label("Connect to a Raspberry Pi", systemImage: "qrcode") }
            }
            if !model.library.hiddenCameras.isEmpty {
                Section("Hidden Cameras") {
                    ForEach(model.library.hiddenCameras) { camera in
                        LabeledContent(model.library.displayName(camera)) {
                            Button("Show") {
                                var preferences = model.library.preferences(for: camera.id)
                                preferences.isHidden = false
                                model.library.setPreferences(preferences, for: camera.id)
                            }
                        }
                    }
                }
            }
            Section {
                Toggle("Live video in the camera list", isOn: $liveGrid)
                if liveGrid { Toggle("Also on mobile data and hotspots", isOn: $liveOnMetered) }
                Toggle("Show stream details", isOn: $showStreamDetails)
            } header: { Text("Viewing") } footer: {
                Text("Up to \(LiveGrid.limit) cameras play at once in the list. Otherwise the list shows the last picture and when it was taken. Stream details are the video format and frames per second.")
            }
            Section {
                NavigationLink {
                    Form { HomePageExportSettings() }.formStyle(.grouped).navigationTitle("Connected Apps")
                } label: { Label("Connected Apps", systemImage: "app.connected.to.app.below.fill") }
                NavigationLink { AboutView() } label: { Label("About Camera Monitor", systemImage: "info.circle") }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }
}

/// Whether the camera list may play live video on the current network.
@MainActor
@Observable
final class LiveGrid {
    static let limit = 4
    private(set) var isMetered = false
    @ObservationIgnored private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let metered = path.isExpensive || path.isConstrained
            Task { @MainActor in self?.isMetered = metered }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    deinit { monitor.cancel() }
}
