import XCTest
@testable import CameraCore

@MainActor
final class CameraLibraryTests: XCTestCase {
    var directory: URL!
    var credentials: InMemoryCredentialStore!

    override func setUp() async throws {
        StubURLProtocol.reset()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("CameraLibraryTests-\(UUID().uuidString)")
        credentials = InMemoryCredentialStore()
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func makeLibrary() -> CameraLibrary {
        let factory = ProviderFactory(urlSessionConfiguration: { StubURLProtocol.configuration() })
        return CameraLibrary(store: ProfileStore(fileURL: directory.appendingPathComponent("connections.json")), credentials: credentials) { factory.provider(for: $0, credential: $1) }
    }

    func testDirectCamerasKeepWorkingWhenHomeServicesIsUnavailable() async throws {
        StubURLProtocol.register(host: "hs.example.ts.net") { _ in .failure(.cannotConnectToHost) }
        let library = makeLibrary()
        try library.load()
        let hs = ConnectionProfile.fixture(.homeServices, "https://hs.example.ts.net", name: "Pi")
        let hls = ConnectionProfile.fixture(.hls, "https://hls.fixture/live.m3u8", name: "Porch")
        let rtsp = ConnectionProfile.fixture(.rtsp, "rtsp://cam.local/s", name: "Drive")
        try library.add(hs, credential: ConnectionCredential(password: "token"))
        try library.add(hls, credential: nil)
        try library.add(rtsp, credential: ConnectionCredential(username: "admin", password: "pw"))

        await library.refreshAll()

        guard case .networkUnavailable = library.states[hs.id]?.error else { return XCTFail("Home Services failure must be reported") }
        XCTAssertEqual(library.allCameras.map(\.name), ["Porch", "Drive"])
        let session = try await library.provider(for: hls.id)!.liveSession(for: CameraID(connectionID: hls.id, nativeID: "stream"))
        XCTAssertEqual(session.streamProtocol, .hls)
    }

    func testFailedRefreshKeepsCachedCamerasWithTheirAge() async throws {
        nonisolated(unsafe) var online = true
        StubURLProtocol.register(host: "hs.example.ts.net") { _ in online ? StubURLProtocol.json("HomeServices/v1/cameras.json") : .failure(.timedOut) }
        let library = makeLibrary()
        let hs = ConnectionProfile.fixture(.homeServices, "https://hs.example.ts.net")
        try library.add(hs, credential: ConnectionCredential(password: "token"))
        await library.refresh(hs.id)
        let firstSuccess = try XCTUnwrap(library.states[hs.id]?.lastSuccess)
        online = false
        await library.refresh(hs.id)
        XCTAssertEqual(library.states[hs.id]?.cameras.count, 1, "cached cameras are not hidden")
        XCTAssertEqual(library.states[hs.id]?.lastSuccess, firstSuccess)
        XCTAssertEqual(library.states[hs.id]?.error, .timedOut)
    }

    func testBackgroundChecksAskServersOnlyAndShowNoProgress() async throws {
        nonisolated(unsafe) var asked = 0
        StubURLProtocol.register(host: "hs.example.ts.net") { _ in asked += 1; return StubURLProtocol.json("HomeServices/v1/cameras.json") }
        let library = makeLibrary()
        let hs = ConnectionProfile.fixture(.homeServices, "https://hs.example.ts.net")
        let hls = ConnectionProfile.fixture(.hls, "https://hls.fixture/live.m3u8", name: "Porch")
        try library.add(hs, credential: ConnectionCredential(password: "token"))
        try library.add(hls, credential: nil)
        await library.refreshAll()
        let porch = CameraID(connectionID: hls.id, nativeID: "stream")
        library.updateStatus(CameraStatus(state: .staleStream, observedAt: Date()), for: porch)
        let before = asked
        await library.refreshServerStatus()
        XCTAssertGreaterThan(asked, before)
        XCTAssertEqual(library.states[hs.id]?.isRefreshing, false)
        XCTAssertEqual(library.camera(porch)?.status?.state, .staleStream, "what the player saw is kept")
    }

    func testAFailedRefreshNeverLeavesACameraOnline() async throws {
        nonisolated(unsafe) var reply = StubURLProtocol.json("HomeServices/v1/cameras-engine-ready.json")
        StubURLProtocol.register(host: "hs.example.ts.net") { _ in reply }
        let library = makeLibrary()
        let hs = ConnectionProfile.fixture(.homeServices, "https://hs.example.ts.net")
        try library.add(hs, credential: ConnectionCredential(password: "token"))
        await library.refresh(hs.id)
        XCTAssertEqual(library.allCameras.first?.status?.state, .online)
        for (failure, expected) in [(StubURLProtocol.Reply.failure(.timedOut), CameraState.offline),
                                    (.response(status: 401, headers: [:], chunks: [Data("{}".utf8)]), .authenticationFailed)] {
            reply = failure
            await library.refresh(hs.id)
            let status = try XCTUnwrap(library.allCameras.first?.status)
            XCTAssertEqual(status.state, expected)
            XCTAssertNotEqual(status.recording, true)
            XCTAssertNotNil(status.detail)
        }
        reply = StubURLProtocol.json("HomeServices/v1/cameras-engine-ready.json")
        await library.refresh(hs.id)
        XCTAssertEqual(library.allCameras.first?.status?.state, .online, "recovers with the server")
    }

    func testAFailedLiveViewReplacesOnlineWithoutWaitingForTheNextCheck() async throws {
        nonisolated(unsafe) var reply = StubURLProtocol.json("HomeServices/v1/cameras-engine-ready.json")
        StubURLProtocol.register(host: "hs.example.ts.net") { _ in reply }
        let library = makeLibrary()
        let hs = ConnectionProfile.fixture(.homeServices, "https://hs.example.ts.net")
        try library.add(hs, credential: ConnectionCredential(password: "token"))
        await library.refresh(hs.id)
        let camera = try XCTUnwrap(library.allCameras.first { $0.status?.state == .online }).id

        // The server is gone: asked at once, so the camera is offline now.
        reply = .failure(.cannotConnectToHost)
        await library.liveViewFailed(camera, state: .staleStream)
        XCTAssertEqual(library.camera(camera)?.status?.state, .offline)

        // The server answers "online" while live view still fails here.
        reply = StubURLProtocol.json("HomeServices/v1/cameras-engine-ready.json")
        await library.refreshServerStatus()
        XCTAssertEqual(library.camera(camera)?.status?.state, .unknown)
        XCTAssertNotNil(library.camera(camera)?.status?.detail)

        await library.liveViewPlays(camera)
        XCTAssertEqual(library.camera(camera)?.status?.state, .online, "live view works again")

        await library.liveViewFailed(camera, state: .unknown)
        XCTAssertEqual(library.camera(camera)?.status?.state, .unknown)
        await library.liveViewClosed(camera)
        XCTAssertEqual(library.camera(camera)?.status?.state, .online, "the server's report counts when nobody is watching")
    }

    func testADirectStreamTakesItsStatusFromThePlayer() async throws {
        let library = makeLibrary()
        let rtsp = ConnectionProfile.fixture(.rtsp, "rtsp://cam.local/s", name: "Drive")
        try library.add(rtsp, credential: nil)
        await library.refreshAll()
        let camera = try XCTUnwrap(library.allCameras.first).id
        await library.liveViewPlays(camera)
        XCTAssertEqual(library.camera(camera)?.status?.state, .online)
        await library.liveViewFailed(camera, state: .staleStream, detail: "The camera ended the stream.")
        XCTAssertEqual(library.camera(camera)?.status?.state, .staleStream)
        await library.liveViewClosed(camera)
        XCTAssertEqual(library.camera(camera)?.status?.state, .staleStream, "leaving does not make it online")
    }

    func testOnlineExpiresButProblemsStay() {
        let seen = Date(timeIntervalSince1970: 1_800_000_000)
        let online = CameraStatus(state: .online, observedAt: seen, recording: true)
        XCTAssertEqual(online.current(at: seen.addingTimeInterval(60)).state, .online)
        let later = online.current(at: seen.addingTimeInterval(CameraStatus.onlineFor + 1))
        XCTAssertEqual(later.state, .unknown)
        XCTAssertNil(later.recording)
        XCTAssertEqual(later.observedAt, seen)
        XCTAssertEqual(CameraStatus(state: .imageUnavailable, observedAt: seen).current(at: seen.addingTimeInterval(86400)).state, .imageUnavailable)
    }

    func testStatesFromANewerVersionReadAsUnknown() throws {
        XCTAssertEqual(try JSONDecoder().decode([CameraState].self, from: Data(#"["online","imageUnavailable","somethingNew"]"#.utf8)), [.online, .imageUnavailable, .unknown])
    }

    func testCredentialsAreIsolatedPerConnection() async throws {
        StubURLProtocol.register(host: "a.example.ts.net") { _ in StubURLProtocol.json("HomeServices/v1/cameras.json") }
        StubURLProtocol.register(host: "b.example.ts.net") { _ in StubURLProtocol.json("HomeServices/v1/cameras.json") }
        let library = makeLibrary()
        let a = ConnectionProfile.fixture(.homeServices, "https://a.example.ts.net")
        let b = ConnectionProfile.fixture(.homeServices, "https://b.example.ts.net")
        try library.add(a, credential: ConnectionCredential(password: "token-a"))
        try library.add(b, credential: ConnectionCredential(password: "token-b"))
        await library.refreshAll()
        XCTAssertEqual(Set(StubURLProtocol.recordedRequests(host: "a.example.ts.net").map { $0.value(forHTTPHeaderField: "Authorization") }), ["Bearer token-a"])
        XCTAssertEqual(Set(StubURLProtocol.recordedRequests(host: "b.example.ts.net").map { $0.value(forHTTPHeaderField: "Authorization") }), ["Bearer token-b"])
    }

    func testRemovingAProfileDeletesOnlyLocalStateAndCredential() async throws {
        StubURLProtocol.register(host: "hs.example.ts.net") { _ in StubURLProtocol.json("HomeServices/v1/cameras.json") }
        let library = makeLibrary()
        let hs = ConnectionProfile.fixture(.homeServices, "https://hs.example.ts.net")
        try library.add(hs, credential: ConnectionCredential(password: "token"))
        await library.refresh(hs.id)
        let before = StubURLProtocol.recordedRequests().count

        try library.remove(hs.id)

        XCTAssertEqual(StubURLProtocol.recordedRequests().count, before, "removal never contacts the server")
        XCTAssertNil(try credentials.credential(for: hs.id))
        XCTAssertTrue(library.profiles.isEmpty)
        let reloaded = makeLibrary()
        try reloaded.load()
        XCTAssertTrue(reloaded.profiles.isEmpty)
    }

    func testProfilesPersistWithoutSecrets() throws {
        let library = makeLibrary()
        let rtsp = ConnectionProfile.fixture(.rtsp, "rtsp://cam.local/s")
        try library.add(rtsp, credential: ConnectionCredential(username: "admin", password: "super-secret"))
        let text = try String(contentsOf: directory.appendingPathComponent("connections.json"), encoding: .utf8)
        XCTAssertFalse(text.contains("super-secret"))
        XCTAssertFalse(text.contains("admin"))
        let reloaded = makeLibrary()
        try reloaded.load()
        XCTAssertEqual(reloaded.profiles.first?.hasCredential, true)
        XCTAssertEqual(reloaded.credential(for: rtsp.id)?.password, "super-secret")
    }
}
