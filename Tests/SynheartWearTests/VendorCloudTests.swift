import XCTest
@testable import SynheartWear

/// WHOOP and Garmin through the real request and decoding code, against canned
/// replies.
final class VendorCloudTests: XCTestCase {
    private let appId = "vendor-cloud-tests"
    private var requests: [URLRequest] = []

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    private func reply(_ status: Int, _ body: String = "") {
        MockURLProtocol.requestHandler = { [unowned self] request in
            requests.append(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (response, Data(body.utf8))
        }
    }

    private func api(signer: WearRequestSigner? = nil, projectId: String? = nil) -> WearServiceAPI {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let client = NetworkClient(
            baseURL: URL(string: "https://api.test.example/wear")!,
            session: URLSession(configuration: configuration),
            auth: WearRequestAuth(appId: appId, apiKey: "key1", signRequest: signer)
        )
        return WearServiceAPI(networkClient: client, projectId: projectId)
    }

    private func whoop(_ api: WearServiceAPI? = nil, userId: String? = "u1") -> WhoopProvider {
        let provider = WhoopProvider(appId: appId, api: api ?? self.api())
        if let userId { provider.simulateConnected(userId: userId) }
        addTeardownBlock { [self] in
            reply(200)
            try await provider.disconnect()
        }
        return provider
    }

    private func garmin(_ api: WearServiceAPI? = nil) -> GarminProvider {
        let provider = GarminProvider(appId: appId, redirectUri: "synheart://oauth/callback", api: api ?? self.api())
        provider.markConnected(userId: "u1")
        addTeardownBlock { [self] in
            reply(200)
            try await provider.disconnect()
        }
        return provider
    }

    private func json(_ request: URLRequest) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: request.sentBody) as? [String: Any])
    }

    private func assertThrows<E: Error>(_ type: E.Type, _ body: () async throws -> Void) async -> E? {
        do {
            try await body()
            XCTFail("Expected \(type)")
        } catch let error as E {
            return error
        } catch {
            XCTFail("Expected \(type), got \(error)")
        }
        return nil
    }

    // MARK: Requests

    func testConnectAsksTheServiceWithTheAppIdAndKey() async throws {
        reply(200, #"{"authorization_url":"https://vendor.example/login","state":"s"}"#)
        let url = try await whoop(userId: nil).authorizationURL(userId: "me")
        XCTAssertEqual(url.absoluteString, "https://vendor.example/login")

        let request = requests[0]
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "https://api.test.example/wear/v1/auth/connect/whoop")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-app-id"), appId)
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-app-key"), "key1")
        let body = try json(request)
        XCTAssertEqual(body["app_id"] as? String, appId)
        XCTAssertEqual(body["user_id"] as? String, "me")
        XCTAssertEqual(body["redirect_uri"] as? String, "synheart://oauth/callback")
    }

    func testASignerReplacesTheKeyAndSeesTheExactRequest() async throws {
        reply(200, #"{"authorization_url":"https://vendor.example/login"}"#)
        let signer: WearRequestSigner = { method, url, body in
            ["x-proof": "\(method) \(url.absoluteString) \(body?.count ?? -1)"]
        }
        _ = try await garmin(api(signer: signer)).authorizationURL()

        let request = requests[0]
        XCTAssertNil(request.value(forHTTPHeaderField: "x-app-key"))
        XCTAssertNil(request.value(forHTTPHeaderField: "x-app-id"))
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "x-proof"),
            "POST https://api.test.example/wear/v1/auth/connect/garmin \(request.sentBody.count)"
        )
    }

    func testAFailingSignerSendsNothing() async {
        struct NoKey: Error {}
        reply(200)
        let provider = whoop(api(signer: { _, _, _ in throw NoKey() }), userId: nil)
        _ = await assertThrows(SynheartWearError.self) { _ = try await provider.authorizationURL() }
        XCTAssertTrue(requests.isEmpty)
    }

    func testABaseURLWithTheVersionWorksAndAPlusSurvives() async throws {
        reply(200)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let client = NetworkClient(
            baseURL: URL(string: "https://h.example/wear/v1")!,
            session: URLSession(configuration: configuration)
        )
        _ = try await client.send(method: "GET", path: "/v1/connections", queryParameters: ["user_id": "a+b"])
        XCTAssertEqual(requests[0].url?.absoluteString, "https://h.example/wear/v1/connections?user_id=a%2Bb")
    }

    // MARK: Redirect

    func testTheRedirectConnectsTheUser() throws {
        for query in ["status=success", "success=true"] {
            let provider = whoop(userId: nil)
            let url = URL(string: "synheart://oauth/callback?\(query)&user_id=u9")!
            XCTAssertEqual(try provider.handleDeepLinkCallback(url), "u9")
            XCTAssertEqual(provider.getUserId(), "u9")
            provider.simulateConnected(userId: "u1")
        }
    }

    func testAFailedOrUnrelatedRedirectConnectsNobody() throws {
        let provider = WhoopProvider(appId: appId + "-none", api: api())
        XCTAssertThrowsError(
            try provider.handleDeepLinkCallback(URL(string: "synheart://oauth/callback?error=access_denied")!)
        )
        XCTAssertNil(try provider.handleDeepLinkCallback(URL(string: "synheart://home?page=1")!))
        XCTAssertFalse(provider.isConnected())
    }

    // MARK: Disconnect

    func testEveryAcceptedDisconnectSignsTheUserOut() async throws {
        let replies: [(Int, String, VendorDisconnectOutcome)] = [
            (200, #"{"status":"disconnected"}"#, .disconnected),
            (202, #"{"status":"revocation_pending"}"#, .revocationPending),
            (404, #"{"error":"connection not found"}"#, .alreadyDisconnected),
        ]
        for (status, body, expected) in replies {
            let provider = whoop()
            reply(status, body)
            let outcome = try await provider.disconnect(scope: .all)
            XCTAssertEqual(outcome, expected)
            XCTAssertFalse(provider.isConnected())
        }
        XCTAssertEqual(requests[0].httpMethod, "DELETE")
        XCTAssertEqual(
            requests[0].url?.absoluteString,
            "https://api.test.example/wear/v1/whoop/oauth/disconnect?app_id=\(appId)&scope=all&user_id=u1"
        )
    }

    func testARefusedDisconnectKeepsTheUserConnected() async {
        for (status, body) in [(404, "404 page not found"), (401, "{}"), (500, "")] {
            let provider = whoop()
            reply(status, body)
            let error = await assertThrows(VendorDisconnectError.self) { try await provider.disconnect() }
            XCTAssertEqual(error?.statusCode, status)
            XCTAssertEqual(provider.getUserId(), "u1")
        }
    }

    func testOneDeviceCanBeUnbound() async throws {
        let provider = garmin()
        reply(200, #"{"status":"device_unbound"}"#)
        let outcome = try await provider.disconnect(scope: .device, deviceId: "d1")
        XCTAssertEqual(outcome, .deviceUnbound)
        XCTAssertEqual(
            requests[0].url?.query,
            "app_id=\(appId)&device_id=d1&scope=device&user_id=u1"
        )
    }

    // MARK: Lists

    func testConnectionsAreListedWithAnUnknownStatus() async throws {
        let provider = whoop()
        reply(200, #"""
        {"connections":[
          {"vendor":"whoop","status":"active","project_id":"p","scopes":["read:sleep"],"connected_at":"2026-12-16T10:00:00.5Z"},
          {"vendor":"garmin","status":"paused","connected_at":null}]}
        """#)
        let list = try await provider.listConnections()
        XCTAssertEqual(requests[0].url?.path, "/wear/v1/connections")
        XCTAssertEqual(list.map(\.status), [.active, .unknown])
        XCTAssertEqual(list[0].scopes, ["read:sleep"])
        XCTAssertNotNil(list[0].connectedAt)
        XCTAssertNil(list[1].connectedAt)
    }

    func testDevicesAreListedWithThisOneMarked() async throws {
        let provider = whoop()
        reply(200, #"""
        {"vendor":"whoop","status":"active","vendor_user_id":42,"devices":[
          {"device_id":"d1","platform":"ios","current":false},
          {"device_id":"d2","platform":"","bound_at":"2026-12-16T10:00:00+03:00","current":true}]}
        """#)
        let listed = try await provider.listDevices()
        let devices = try XCTUnwrap(listed)
        XCTAssertEqual(requests[0].url?.path, "/wear/v1/connections/whoop/devices")
        XCTAssertEqual(devices.vendorUserId, "42")
        XCTAssertEqual(devices.currentDevice?.deviceId, "d2")
        XCTAssertNil(devices.currentDevice?.platform)
        XCTAssertEqual(
            devices.currentDevice?.boundAt,
            ISO8601DateFormatter().date(from: "2026-12-16T07:00:00Z")
        )
    }

    func testNoConnectionIsNilAndAMissingRouteIsAnError() async throws {
        let provider = whoop()
        reply(404, #"{"error":"Connection not found"}"#)
        let none = try await provider.listDevices()
        XCTAssertNil(none)
        reply(404, "404 page not found")
        _ = await assertThrows(VendorConnectionsError.self) { _ = try await provider.listDevices() }
        reply(200, "<html>")
        _ = await assertThrows(VendorConnectionsError.self) { _ = try await provider.listConnections() }
    }

    // MARK: Data

    func testAScoredRecoveryGivesHRVInMilliseconds() async throws {
        let provider = whoop(api(projectId: "p1"))
        reply(200, #"""
        {"data":[{"cycle_id":1,"created_at":"2026-12-16T06:00:00Z",
          "score":{"recovery_score":61,"resting_heart_rate":52,"hrv_rmssd_milli":48.5,"spo2_percentage":null}}]}
        """#)
        let records = try await provider.fetchRecovery(limit: 1)
        XCTAssertEqual(requests[0].url?.path, "/wear/v1/whoop/data/u1/recovery")
        XCTAssertEqual(requests[0].url?.query, "app_id=\(appId)&limit=1&project_id=p1")
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.metrics["hrv_rmssd"], 48.5)
        XCTAssertEqual(records.first?.metrics["hr"], 52)
        XCTAssertNil(records.first?.metrics["spo2"])
    }

    func testANightCountsItsStagesNotTheTimeInBed() async throws {
        let provider = whoop()
        reply(200, #"""
        {"records":[{"start":"2026-12-16T00:00:00Z","end":"2026-12-16T09:00:00Z","score":{"stage_summary":{
          "total_in_bed_time_milli":32400000,"total_light_sleep_time_milli":14400000,
          "total_slow_wave_sleep_time_milli":5400000,"total_rem_sleep_time_milli":7200000}}}]}
        """#)
        let night = try await provider.fetchSleep().first
        XCTAssertEqual(night?.metrics["sleep_duration_hours"], 7.5)
        XCTAssertEqual(night?.metrics["rem_duration_minutes"], 120)
    }

    func testAGarminBackfillNamesItsDatesAsTheServiceExpects() async throws {
        let provider = garmin()
        reply(202, #"{"status":"queued"}"#)
        let start = Date(timeIntervalSince1970: 1_796_083_200)
        let accepted = try await provider.requestBackfill(
            summaryType: .sleeps, startDate: start, endDate: start.addingTimeInterval(86_400)
        )
        XCTAssertTrue(accepted)
        XCTAssertEqual(requests[0].url?.path, "/wear/v1/garmin/backfill/u1/sleeps")
        let body = try json(requests[0])
        XCTAssertEqual(body["start_time"] as? String, ISO8601DateFormatter().string(from: start))
        XCTAssertNotNil(body["end_time"])
    }
}

private extension URLRequest {
    /// The body as sent; URLSession hands it to a URLProtocol as a stream.
    var sentBody: Data {
        if let httpBody { return httpBody }
        guard let stream = httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(buffer, count: count)
        }
        return data
    }
}
