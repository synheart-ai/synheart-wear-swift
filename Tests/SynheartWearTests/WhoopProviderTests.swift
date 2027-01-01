import XCTest
@testable import SynheartWear

final class WhoopProviderTests: XCTestCase {
    var provider: WhoopProvider!
    let testAppId = "test-app-id"
    let testBaseURL = URL(string: "https://api.test.com")!
    let testRedirectUri = "testapp://oauth/callback"
    
    override func setUp() {
        super.setUp()
        provider = WhoopProvider(
            appId: testAppId,
            baseUrl: testBaseURL,
            redirectUri: testRedirectUri
        )
    }
    
    override func tearDown() {
        provider = nil
        super.tearDown()
    }
    
    // MARK: - Initialization Tests
    
    func testInitialization() {
        XCTAssertNotNil(provider)
        XCTAssertEqual(provider.vendor, .whoop)
        XCTAssertFalse(provider.isConnected())
        XCTAssertNil(provider.getUserId())
    }
    
    func testInitializationWithDefaults() {
        let defaultProvider = WhoopProvider(appId: "test-app")
        XCTAssertNotNil(defaultProvider)
        // Should use default baseURL and redirectUri
    }
    
    // MARK: - Connection State Tests
    
    func testIsConnectedWhenNotConnected() {
        XCTAssertFalse(provider.isConnected())
    }
    
    func testGetUserIdWhenNotConnected() {
        XCTAssertNil(provider.getUserId())
    }
    
    // MARK: - OAuth Flow Tests
    
    @available(*, deprecated)
    func testConnectWithCodeSaysItIsNoLongerSupported() async {
        do {
            try await provider.connectWithCode(code: "c", state: "s", redirectUri: testRedirectUri)
            XCTFail("Should throw")
        } catch {
            XCTAssertFalse(provider.isConnected())
        }
    }

    // MARK: - Disconnect Tests
    
    func testDisconnectWhenNotConnected() async throws {
        // Disconnect when not connected should succeed (no-op)
        try await provider.disconnect()
        XCTAssertFalse(provider.isConnected())
    }
    
    // MARK: - Data Fetching Tests
    
    func testFetchRecoveryWhenNotConnected() async {
        do {
            _ = try await provider.fetchRecovery()
            XCTFail("Should throw notConnected when not connected")
        } catch SynheartWearError.notConnected {
            // Expected
            XCTAssertTrue(true)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
    
    func testFetchSleepWhenNotConnected() async {
        do {
            _ = try await provider.fetchSleep()
            XCTFail("Should throw notConnected when not connected")
        } catch SynheartWearError.notConnected {
            // Expected
            XCTAssertTrue(true)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
    
    func testFetchWorkoutsWhenNotConnected() async {
        do {
            _ = try await provider.fetchWorkouts()
            XCTFail("Should throw notConnected when not connected")
        } catch SynheartWearError.notConnected {
            // Expected
            XCTAssertTrue(true)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
    
    func testFetchCyclesWhenNotConnected() async {
        do {
            _ = try await provider.fetchCycles()
            XCTFail("Should throw notConnected when not connected")
        } catch SynheartWearError.notConnected {
            // Expected
            XCTAssertTrue(true)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
