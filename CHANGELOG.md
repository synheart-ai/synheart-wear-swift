# Changelog

All notable changes to this package will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.5.0] - 2027-01-01

### Added
- **App key and request signing for the cloud.** `SynheartWearConfig` and the
  providers take `apiKey`, `projectId` and `signRequest`. Requests carry the app
  id and key, or the signer's headers instead. Before, they carried neither.
- `WhoopProvider` and `GarminProvider`: `handleDeepLinkCallback(_:)` and
  `markConnected` finish a sign-in from the redirect. `authorizationURL(userId:)`
  returns the sign-in page for an app that shows it itself.
- `disconnect(scope:deviceId:)` returns a `VendorDisconnectOutcome` and can unbind
  only this device. `listConnections` and `listDevices` list the user's vendor
  connections and the devices bound to them.
- `SleepNightSummary` has `lightMinutes`, `awakeMinutes`, `sleepLatencyMinutes`,
  `sleepStart` and `sleepEnd`.

### Fixed
- **WHOOP and Garmin sign-in works.** `connect()` called a route the service no
  longer has. It now uses `auth/connect/{vendor}`.
- **A failed WHOOP or Garmin disconnect no longer looks like success.** When the
  service refuses, `disconnect()` throws a `VendorDisconnectError`,
  and the user stays connected. Before, the failure was ignored and the connection stayed on the server.
- A Garmin backfill uses the right route, and names its dates `start_time` and
  `end_time` as the service expects.
- WHOOP `hrv_rmssd` is in milliseconds, like every other source. It was divided
  by 1000.
- WHOOP `sleep_duration_hours` is the time asleep, not the time in bed.
- **One night is one night.** `fetchSleepNights` split a night that crossed
  midnight across two days and added naps to it. It now keeps nights whole and
  reports the longest per wake day. Overlapping unstaged records count once,
  and `fetchOvernightPhysiology` files the whole night under its wake day.

### Changed
- `WhoopProvider.connectWithCode` is deprecated and always throws: the service
  exchanges the code itself. Pass the redirect to `handleDeepLinkCallback`.

## [0.4.5] - 2026-11-19

### Security
- **Vendor sign-in pages open only over `https`.** Oura, Fitbit, WHOOP and
  Garmin `connect()` opened whatever authorization URL the backend returned.
  A URL that is not absolute `https` (plain `http`, another scheme, a relative
  path) is now refused as an invalid response instead of opened.

## [0.4.4] - 2026-11-17

### Fixed
- **`OvernightPhysiologySummary.restingHrBpm` is the resting heart rate.**
  `HealthKitHistoryReader.fetchOvernightPhysiology` put the mean heart rate
  while asleep there. It now reads HealthKit's `.restingHeartRate` (the day's
  median when there are several) and is nil on a day without one. The asleep
  mean moves to the new `overnightHrBpm` field (the initializer's new
  parameter defaults to nil). A day with a resting-HR sample but no sleep now
  gets an entry. Request read access to `.restingHeartRate` for it.

### Changed
- `requestPermissions` asks for `.restingHeartRate` along with `.heartRate`.

## [0.4.3] - 2026-11-12

### Fixed
- **Overnight HRV from HealthKit is reported as SDNN.** `HealthKitHistoryReader`
  put HealthKit's SDNN into `OvernightPhysiologySummary.hrvRmssdMs`, so it
  could be stored as an RMSSD baseline. It now fills the new `hrvSdnnMs` and
  leaves `hrvRmssdMs` nil. The existing initializer is unchanged; `hrvSdnnMs`
  defaults to nil.
- **The local cache is now encrypted.** `enableEncryption` was accepted but
  ignored, and sessions were written as plain JSON. Sessions are now sealed
  with AES-256-GCM (CryptoKit) under a key kept in the Keychain
  (after-first-unlock, this device only), and written with file protection on
  iOS and watchOS. A tampered record is dropped instead of returned. If the
  key can't be obtained, the session is not cached rather than stored
  unencrypted. Plaintext files left by earlier versions are deleted when
  encryption is on.
- **`getCachedSessions` respects the date range before the limit.** It took
  the first `limit` files in directory order and then filtered, so it could
  return too few sessions, or not the newest. It now filters, sorts newest
  first, then applies the limit.

## [0.4.2] - 2026-11-02

### Fixed
- **Builds for iOS 13–15 and watchOS 8 again.** `HealthKitHistoryReader`
  referenced the iOS 16 / watchOS 9 sleep stages (`asleepDeep`, `asleepREM`)
  without an availability check, so any app targeting below iOS 16 failed to
  compile the package. The stages are now read only where they exist; on older
  systems sleep still totals, with no deep/REM breakdown.
- **Real-time reads are rate-limited.** `streamHR` (every 3 s), `streamHRV`
  (every 5 s) and `streamHRAsync` call `readMetrics(isRealTime: true)` on every
  tick, and each call also ran a 24-hour HealthKit step-count statistics query
  and, for a connected WHOOP or Garmin account, a network fetch of the last
  24 hours. Real-time ticks now re-query steps at most every 60 s (reusing the
  last day total in between) and fetch cloud records at most every 15 min. The
  heart-rate read itself (latest sample in the last 60 s) still runs every
  tick. Non real-time reads are unchanged.

## [0.4.0] - 2026-05-15

Adds Fitbit + Oura cloud providers to reach parity with the
Flutter / Kotlin siblings, contracts the public API surface for
long-term stability, and switches documentation to the central
Mintlify site.

### Added
- **FitbitProvider** and **OuraProvider** — cloud OAuth + data fetch
  via the Synheart Wear API, mirroring the Flutter SDK contract. Both
  conform to `WearableProvider`. New `.oura` case on `DeviceAdapter`;
  Fitbit was previously a placeholder. Wired into `SynheartWear` via
  `fitbit` / `oura` accessors and `getProvider(.fitbit|.oura)`.
- Generic vendor endpoints on `WearServiceAPI`:
  `initiateVendorOAuth`, `fetchVendorData`, `disconnectVendor`.
- README "Documentation" section links to the central Mintlify docs
  site at <https://docs.synheart.ai/synheart-wear/swift> — single
  source of truth shared with the Kotlin / Flutter siblings.

### Changed
- **Public API surface contracted** for first OSS release:
  `RamenClient`, `RamenConfig`, `RamenEvent`, `RamenConnectionState`,
  `RamenError`, `RamenErrorCode`, `RamenAckStatus` — all `internal`.
  `HeartRateParser` (BLE HRM impl detail) — `internal`. The Ramen
  facade is not yet wired through `SynheartWear`; ship it as part of
  a future push-streaming release rather than as public surface today.

### Fixed
- `NetworkClient` no longer dumps the full raw JSON response body of
  every API call to stdout via `print(...)`. The previous behavior
  exposed biometric values, vendor user IDs, and OAuth state in
  process logs of every consumer app — and was unconditional, with
  no debug flag. Decoding errors now surface a structured
  `DecodingError` description without including the response body.

### Removed
- Per-repo `docs/` scaffold (PROVIDERS, STREAMING, ARCHITECTURE,
  BLE_HRM, APPLE_HEALTH_XML). The same content lives in the central
  docs site; keeping a parallel copy here was a drift trap.

## [0.3.0] - 2026-05-07

OSS launch release. Adds Apple Health XML backfill import, renames
the platform-health adapter for clarity, and scrubs internal /
fabricated language from public docs.

### Added
- **Apple Health XML backfill** — new `AppleXmlImport` module with a
  streaming SAX parser (`AppleHealthXmlParser`), top-level
  orchestrator (`AppleHealthXmlImport`), and a SHA-256 idempotency
  key recipe (`IdempotencyKey`). Designed for multi-hundred-MB
  `export.xml` files without blowing past the 200 MB memory budget.
- Public types: `AppleHealthSample`, `AppleHealthMetric`,
  `AppleXmlIngestSink`.

### Breaking
- **`DeviceAdapter.appleHealthKit` renamed to
  `DeviceAdapter.platformHealth`.** The enum value has always covered
  both Apple HealthKit (iOS) and Health Connect (Android via the
  Flutter binding) — the new name reflects what it actually does.
  Update any `.appleHealthKit` reference in your code to
  `.platformHealth`.

### Changed
- README repo URLs corrected: `synheart-wear-swift` (was `-ios`),
  `synheart-edge-watch-ios` (was `synheart-wear-watch-ios`).
- Removed stale CocoaPods snippet (`pod 'SynheartWear', '~> 0.2.0'`)
  — there is no `.podspec` in the repo. Swift Package Manager is the
  supported install path.
- Removed invented `v0.1.1 - Metric Extraction Improvements` entry
  from "Recent Updates".
- Footer puffery removed.

[Unreleased]: https://github.com/synheart-ai/synheart-wear-swift/compare/v0.4.2...HEAD
[0.4.2]: https://github.com/synheart-ai/synheart-wear-swift/compare/v0.4.1...v0.4.2
[0.3.0]: https://github.com/synheart-ai/synheart-wear-swift/releases/tag/v0.3.0
