// Home Page summary v1. Ship with ConnectedAppsCore.swift and ConnectedAppsUI.swift.
// Summaries reach Home Page only through approved, encrypted Connected Apps grants.
// Consumer copies have no dependency on another checkout.
import Foundation
import CryptoKit
import SwiftUI

struct HomePageExportItem: Codable, Equatable {
    var id: String
    var revision: String
    var priority: String
    var title: String
    var detail: String? = nil
    var createdAt: Date = .distantPast
    var expiresAt: Date? = nil
    var actionID: String? = nil
    var originID: String? = nil
}
struct HomePageExportContent: Equatable {
    var sourceID: String
    var summary: String
    var state = "normal"
    var items: [HomePageExportItem] = []
}
private struct HomePageExportSnapshot: Codable {
    var schemaVersion = 1
    var sourceID: String
    var generatedAt: Date
    var expiresAt: Date
    var summary: String
    var state: String
    var items: [HomePageExportItem]
}

/// Builds the source summary and hands it to Connected Apps, which delivers it only to
/// apps the owner approved in Connected Apps settings.
@MainActor final class HomePageExport {
    static let shared = HomePageExport()
    private var latest: HomePageExportContent?
    private var heartbeatTask: Task<Void, Never>?
    private var onsets: [String: (String, Date)] = [:]
    private static var isolated: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil || environment["XCTestBundlePath"] != nil
            || NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.arguments.contains { arg in
                ["uitest", "fixture", "acceptance", "isolated"].contains { arg.lowercased().contains($0) }
            }
    }
    private init() {
        guard !Self.isolated else { return }
        // The former public summary broadcast was removed; drop its opt-in and its last file.
        UserDefaults.standard.removeObject(forKey: "homePageExport.enabled.v1")
        let legacy = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("HomePageShare/" + (Bundle.main.bundleIdentifier ?? "source") + "/summary.json")
        DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: legacy) }
    }
    func update(_ content: HomePageExportContent) {
        if !Self.isolated, let latest {
            let currentIDs = Set(content.items.map(\.id))
            for item in latest.items where !currentIDs.contains(item.id) {
                onsets[item.id] = nil
                UserDefaults.standard.removeObject(forKey: "homePageExport.onset.\(latest.sourceID).\(item.id)")
            }
        }
        latest = content; heartbeat()
    }
    static func revision(_ identities: [String]) -> String {
        SHA256.hash(data: Data(identities.sorted().joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
    }
    /// Used by menu-bar / AppKit apps whose dashboard window can be absent.
    func start(summary: @escaping @MainActor () -> HomePageExportContent?) {
        guard heartbeatTask == nil else { return }
        heartbeatTask = Task {
            while !Task.isCancelled {
                if let content = summary() { update(content) }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
    func heartbeat() {
        guard !Self.isolated, let latest else { return }
        let now = Date()
        var items = latest.items
        for index in items.indices {
            let item = items[index]
            if onsets[item.id]?.0 != item.revision {
                let key = "homePageExport.onset.\(latest.sourceID).\(item.id)"
                let saved = UserDefaults.standard.dictionary(forKey: key)
                let date = saved?["revision"] as? String == item.revision ? (saved?["date"] as? Date ?? now) : now
                onsets[item.id] = (item.revision, date)
                UserDefaults.standard.set(["revision": item.revision, "date": date], forKey: key)
            }
            items[index].createdAt = onsets[item.id]?.1 ?? now
            items[index].revision = item.revision + "|" + String(Int(items[index].createdAt.timeIntervalSince1970))
            items[index].expiresAt = now.addingTimeInterval(900)
        }
        let snapshot = HomePageExportSnapshot(sourceID: latest.sourceID, generatedAt: now,
            expiresAt: now.addingTimeInterval(900), summary: latest.summary, state: latest.state, items: items)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601; encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(snapshot) else { return }
        ConnectedApps.shared.publish(data)
    }
}

struct HomePageExportSettings: View {
    var body: some View { ConnectedAppsSettings() }
}

private struct HomePageExportModifier: ViewModifier {
    var summary: @MainActor () -> HomePageExportContent
    func body(content: Content) -> some View {
        content.onAppear { HomePageExport.shared.update(summary()) }
            .onChange(of: summary()) { _, value in HomePageExport.shared.update(value) }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    guard !Task.isCancelled else { return }
                    HomePageExport.shared.update(summary())
                }
            }
    }
}
extension View {
    func homePageExport(_ summary: @autoclosure @escaping @MainActor () -> HomePageExportContent) -> some View { modifier(HomePageExportModifier(summary: summary)).connectedApps() }
}

extension AppModel {
    var homePageSummary: HomePageExportContent {
        let cameras = library.orderedCameras
        let failures = library.states.values.filter { $0.error != nil }.count
        let unavailable = cameras.filter { camera in
            guard let state = camera.status?.current().state else { return false }
            return state != .online && state != .unknown
        }
        let initialized = !library.states.isEmpty
        let recording = cameras.filter { $0.status?.current().recording == true }.count
        let recordingKnown = cameras.contains { $0.status?.recording != nil }
        var alerts: [HomePageExportItem] = []
        if failures > 0 { alerts.append(.init(id: "connections", revision: String(failures), priority: "critical", title: "\(failures) camera connections need attention", actionID: "connections")) }
        if !unavailable.isEmpty {
            alerts.append(.init(id: "availability", revision: HomePageExport.revision(unavailable.map { "\($0.id)-\($0.status!.state.rawValue)" }),
                                priority: "critical", title: "\(unavailable.count) cameras report an availability problem", actionID: "cameras"))
        }
        let recent = homePageObservedAlerts.values.flatMap { $0 }.filter { $0.time > Date().addingTimeInterval(-3600) }
        if !recent.isEmpty {
            alerts.append(.init(id: "recent-alerts", revision: HomePageExport.revision(recent.map(\.id)), priority: "pending",
                                title: "\(recent.count) recently fetched camera alerts", actionID: "cameras"))
        }
        let summary = initialized ? "\(cameras.count) known cameras · " + (recordingKnown ? "\(recording) reported recording" : "recording status unavailable") : "Camera connections not refreshed"
        return .init(sourceID: "camera-monitor", summary: summary,
                     state: initialized ? (alerts.isEmpty ? "normal" : "attention") : "unavailable", items: alerts)
    }
}
