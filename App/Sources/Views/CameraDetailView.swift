import CameraCore
import SwiftUI

/// One camera: the picture first, then how it is doing, then what you can do.
struct CameraDetailView: View {
    @Environment(AppModel.self) private var model
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    let camera: CameraDescriptor

    @State private var armingError: String?
    @State private var isChangingArming = false
    @State private var frame = LiveFrame()
    @State private var restart = 0
    @State private var picture: Picture?
    @State private var isTakingPicture = false
    @State private var pictureError: String?
    @State private var isFullScreen = false

    var body: some View {
        GeometryReader { window in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    player.frame(maxHeight: max(200, window.size.height * (window.size.width > window.size.height ? 0.82 : 0.7)))
                        .frame(maxWidth: .infinity)
                    actions
                    StatusSummary(status: camera.status, isDirectStream: model.library.profile(camera.id.connectionID)?.kind.playerReportsStatus == true)
                    if camera.capabilities.arming.isSupported { armingControl }
                    links
                }
                .padding()
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(model.library.displayName(camera))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $isFullScreen) { FullScreenCamera(camera: camera) }
        #endif
        .sheet(item: $picture) { PictureSheet(picture: $0) }
        .toolbar {
            ToolbarItem {
                let preferences = model.library.preferences(for: camera.id)
                Button {
                    var updated = preferences
                    updated.isFavorite.toggle()
                    model.library.setPreferences(updated, for: camera.id)
                    model.reloadWidgets()
                } label: {
                    Label(preferences.isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: preferences.isFavorite ? "star.fill" : "star")
                }
                .accessibilityIdentifier("detail.favorite")
            }
            ToolbarItem {
                Button("Reconnect", systemImage: "arrow.clockwise") { restart += 1 }
                    .help("Start the live view again")
                    .disabled(camera.capabilities.liveView == nil)
                    .accessibilityIdentifier("player.reconnect")
            }
        }
    }

    @ViewBuilder private var player: some View {
        if camera.capabilities.liveView == nil {
            PlayerMessage(symbol: "video.slash", message: camera.capabilities.liveViewUnavailableReason ?? "This camera has no live view.")
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        } else if isFullScreen {
            // One stream at a time: the full-screen view has it now.
            Color.black.aspectRatio(16 / 9, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            LivePlayerContainer(camera: camera, frame: frame, restart: restart)
        }
    }

    @Environment(\.dynamicTypeSize) private var textSize

    /// Side by side, or one below the other when the text is very large.
    private var sideBySide: AnyLayout { textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12)) }

    @ViewBuilder private var actions: some View {
        if camera.capabilities.liveView != nil {
            VStack(alignment: .leading, spacing: 8) {
                sideBySide {
                    Button { takePicture() } label: {
                        Label("Take Picture", systemImage: "camera").frame(maxWidth: .infinity)
                    }
                    .disabled(isTakingPicture)
                    .accessibilityIdentifier("detail.picture")
                    #if os(iOS)
                    Button { isFullScreen = true } label: {
                        Label("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right").frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("detail.fullScreen")
                    #else
                    Button { openWindow(id: "camera", value: camera.id) } label: {
                        Label("Open in New Window", systemImage: "macwindow.badge.plus").frame(maxWidth: .infinity)
                    }
                    #endif
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .frame(maxWidth: 560)
                if let pictureError { Text(pictureError).font(.callout).foregroundStyle(.secondary) }
            }
        }
    }

    private var links: some View {
        VStack(spacing: 0) {
            if camera.capabilities.history.isSupported {
                row("Recordings", "film.stack", id: "detail.recordings") { RecordingsView(camera: camera) }
                Divider().padding(.leading, 52)
            }
            if let connection = model.library.profile(camera.id.connectionID), model.library.supportsAlerts(connection.id) || connection.options.notifications != nil {
                row("Alerts", "bell", id: "detail.alerts") { AlertsView(profile: connection) }
                Divider().padding(.leading, 52)
            }
            row("Camera Settings", "slider.horizontal.3", id: "detail.settings") { CameraSettingsView(camera: camera) }
        }
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func row<Destination: View>(_ title: String, _ symbol: String, id: String, @ViewBuilder to destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(.tint).frame(minWidth: 28).accessibilityHidden(true)
                Text(title)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func takePicture() {
        isTakingPicture = true
        pictureError = nil
        Task {
            defer { isTakingPicture = false }
            if let data = await frame.picture() {
                picture = Picture(data: data, camera: model.library.displayName(camera))
            } else {
                pictureError = "There is no live picture to save yet. Wait until the video plays and try again."
            }
        }
    }

    /// Servers describe it in their own words; the usual case gets plain ones.
    private static func plain(_ effect: String) -> String {
        effect.localizedCaseInsensitiveContains("notifications only") ? "Sends an alert when something moves. It keeps recording either way." : "When this is on: \(effect)."
    }

    private var armingControl: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(get: { camera.status?.armed ?? false }, set: { setArmed($0) })) {
                Label(model.library.profile(camera.id.connectionID)?.kind == .workspaceCamera ? "Away mode" : "Watch for Motion", systemImage: "figure.walk.motion")
            }
            .disabled(isChangingArming)
            .accessibilityIdentifier("detail.arming")
            if let effect = camera.capabilities.armingEffect {
                Text(Self.plain(effect)).font(.caption).foregroundStyle(.secondary)
            }
            if let armingError {
                Label(armingError, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.red)
            }
        }
        .padding(12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func setArmed(_ armed: Bool) {
        guard let provider = model.library.provider(for: camera.id.connectionID) else { return }
        isChangingArming = true
        armingError = nil
        Task {
            defer { isChangingArming = false }
            do {
                let result = try await provider.setArmed(armed, for: camera.id)
                var status = camera.status ?? CameraStatus(state: .unknown, observedAt: Date())
                status.armed = result
                status.observedAt = Date()
                model.library.updateStatus(status, for: camera.id)
            } catch {
                armingError = describe(error)
            }
        }
    }
}

#if os(iOS)
/// The picture alone. Tap to show or hide the close button.
private struct FullScreenCamera: View {
    @Environment(\.dismiss) private var dismiss
    let camera: CameraDescriptor

    var body: some View {
        LivePlayerContainer(camera: camera, style: .fullScreen)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .ignoresSafeArea()
            .overlay(alignment: .topLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline).foregroundStyle(.white).frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .padding()
                .accessibilityLabel("Close")
                .accessibilityIdentifier("fullScreen.close")
            }
            .statusBarHidden()
    }
}
#endif

struct StatusSummary: View {
    private let status: CameraStatus?
    private let isDirectStream: Bool

    init(status: CameraStatus?, isDirectStream: Bool) {
        self.status = status?.current()
        self.isDirectStream = isDirectStream
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            StatusDot(status: status).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                if let status {
                    Text(status.state.displayName).font(.headline)
                    if let help = status.state == .unknown ? status.detail ?? status.state.advice : status.state.advice { Text(help).font(.callout) }
                    Text("Checked \(status.observedAt.relativeDescription)").font(.caption).foregroundStyle(.secondary)
                    if status.recording == true {
                        Label("Recording now", systemImage: "record.circle").font(.callout).foregroundStyle(.red)
                    }
                } else {
                    Text(isDirectStream ? "Connecting…" : "Not checked yet").font(.headline)
                }
            }
        }
    }
}

/// Technical: what the connection offers for this camera. Shown in Camera Settings.
struct CapabilityList: View {
    let capabilities: CameraCapabilities

    var body: some View {
        row("Live view", capabilities.liveView.map { _ in FeatureSupport.supported } ?? .unsupported(reason: capabilities.liveViewUnavailableReason ?? "Unavailable"), detail: capabilities.liveView?.displayName)
        row("Recording while the app is closed", capabilities.serverRecording)
        row("Recording history", capabilities.history)
        row("Playback of recordings", capabilities.playback)
        row("Saving recordings", capabilities.export)
        row("Deleting recordings", capabilities.deletion, detail: capabilities.deletionGranularity?.displayName)
        row("Motion events", capabilities.motionEvents)
        row("Motion notifications", capabilities.notifications, detail: capabilities.notificationTransport.map { "via \($0) from the server" })
        row("Turning motion watching on and off", capabilities.arming)
        row("Camera settings", capabilities.settings)
    }

    private func row(_ title: String, _ support: FeatureSupport, detail: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: support.isSupported ? "checkmark.circle.fill" : "minus.circle")
                .foregroundStyle(support.isSupported ? .green : .secondary)
                .accessibilityLabel(support.isSupported ? "Available" : "Not available")
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail, support.isSupported {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                if let reason = support.reason {
                    Text(reason).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
