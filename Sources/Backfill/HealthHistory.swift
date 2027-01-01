// SPDX-License-Identifier: Apache-2.0
//
// Historical HealthKit read contract. Consumed by
// `SynheartCore.Backfill.HealthKitRuntimeSink` in synheart-core-swift
// to seed the runtime SRM from Apple Health history at install / login.
//
// Parallels Flutter's `HealthAdapter.fetchSleepNights` /
// `fetchOvernightPhysiology` in synheart_wear, and the Kotlin
// `HealthHistoryReader` in synheart-wear-kotlin's
// `ai.synheart.wear.backfill` package — wear owns HealthKit SDK calls,
// core owns aggregation and runtime push.

import Foundation

/// Summary of one night, keyed by local wake-day (the day it ended in the
/// caller-supplied time zone). Sleep less than 90 minutes apart is one night;
/// a day with more than one, such as a nap, keeps the longest.
public struct SleepNightSummary: Equatable, Sendable {
    /// The sleep stages added up, else the time recorded as asleep. Time
    /// recorded only as awake or in bed never counts.
    public let totalAsleepMinutes: Double
    /// Nil when the source recorded none, as are `remMinutes` and `lightMinutes`.
    public let deepMinutes: Double?
    public let remMinutes: Double?
    public let lightMinutes: Double?
    public let awakeMinutes: Double
    /// Time from the start of the night to the first sleep; nil when the
    /// source doesn't show one.
    public let sleepLatencyMinutes: Double?
    /// First sleep, or the start of the night when nothing in it says asleep.
    public let sleepStart: Date?
    /// End of the last sleep, or of the night.
    public let sleepEnd: Date?

    public init(
        totalAsleepMinutes: Double,
        deepMinutes: Double?,
        remMinutes: Double?,
        lightMinutes: Double? = nil,
        awakeMinutes: Double = 0,
        sleepLatencyMinutes: Double? = nil,
        sleepStart: Date? = nil,
        sleepEnd: Date? = nil
    ) {
        self.totalAsleepMinutes = totalAsleepMinutes
        self.deepMinutes = deepMinutes
        self.remMinutes = remMinutes
        self.lightMinutes = lightMinutes
        self.awakeMinutes = awakeMinutes
        self.sleepLatencyMinutes = sleepLatencyMinutes
        self.sleepStart = sleepStart
        self.sleepEnd = sleepEnd
    }
}

/// Per-night overnight physiology keyed by local wake-day.
///
/// `overnightHrBpm` and HRV are averaged over the sleep window(s) for that
/// day. RMSSD and SDNN are different statistics and are never reported as
/// each other: HealthKit records SDNN only, so `HealthKitHistoryReader`
/// fills `hrvSdnnMs` and leaves `hrvRmssdMs` nil.
///
/// `restingHrBpm` is HealthKit's resting-heart-rate sample for the day (the
/// median when there are several). It is nil when there is none or read
/// access wasn't granted, and is never derived from the sleep samples.
/// Before 0.4.4 it carried the mean heart rate asleep, which is now
/// `overnightHrBpm`.
///
/// A field is nil when there was nothing to read — the runtime treats nils
/// as "missing for this day" rather than zero.
public struct OvernightPhysiologySummary: Equatable, Sendable {
    public let hrvRmssdMs: Double?
    public let hrvSdnnMs: Double?
    public let restingHrBpm: Double?
    public let overnightHrBpm: Double?

    public init(
        hrvRmssdMs: Double?,
        restingHrBpm: Double?,
        hrvSdnnMs: Double? = nil,
        overnightHrBpm: Double? = nil
    ) {
        self.hrvRmssdMs = hrvRmssdMs
        self.hrvSdnnMs = hrvSdnnMs
        self.restingHrBpm = restingHrBpm
        self.overnightHrBpm = overnightHrBpm
    }
}

/// One asleep span, and the end of the night it belongs to.
struct SleepWindow: Equatable {
    let start: Date
    let end: Date
    let nightEnd: Date

    init(start: Date, end: Date, nightEnd: Date? = nil) {
        self.start = start
        self.end = end
        self.nightEnd = nightEnd ?? end
    }
}

/// Builds the per-day overnight summaries from raw samples.
///
/// Heart rate and HRV (SDNN) are averaged over the samples inside each
/// window and filed under the day its night ended in `timeZone`. Resting
/// heart rate is the median of that local day's resting-HR samples; a day
/// with one but no sleep still gets an entry.
func summarizeOvernight(
    windows: [SleepWindow],
    heartRate: [(Date, Double)],
    hrvSdnn: [(Date, Double)],
    restingHeartRate: [(Date, Double)],
    timeZone: TimeZone
) -> [Date: OvernightPhysiologySummary] {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = timeZone

    var byDay: [Date: (hrSum: Double, hrN: Int, hrvSum: Double, hrvN: Int)] = [:]
    for window in windows {
        let wakeDay = cal.startOfDay(for: window.nightEnd)
        var acc = byDay[wakeDay] ?? (0.0, 0, 0.0, 0)
        for (t, bpm) in heartRate where t >= window.start && t < window.end {
            acc.hrSum += bpm; acc.hrN += 1
        }
        for (t, sdnn) in hrvSdnn where t >= window.start && t < window.end {
            acc.hrvSum += sdnn; acc.hrvN += 1
        }
        byDay[wakeDay] = acc
    }

    var restingByDay: [Date: [Double]] = [:]
    for (t, bpm) in restingHeartRate where bpm > 0 {
        restingByDay[cal.startOfDay(for: t), default: []].append(bpm)
    }

    var out: [Date: OvernightPhysiologySummary] = [:]
    for day in Set(byDay.keys).union(restingByDay.keys) {
        let a = byDay[day]
        // HealthKit's HRV is SDNN; it must not reach an RMSSD baseline.
        out[day] = OvernightPhysiologySummary(
            hrvRmssdMs: nil,
            restingHrBpm: restingByDay[day].map(median),
            hrvSdnnMs: a.flatMap { $0.hrvN > 0 ? $0.hrvSum / Double($0.hrvN) : nil },
            overnightHrBpm: a.flatMap { $0.hrN > 0 ? $0.hrSum / Double($0.hrN) : nil }
        )
    }
    return out
}

private func median(_ values: [Double]) -> Double {
    let s = values.sorted()
    let mid = s.count / 2
    return s.count % 2 == 1 ? s[mid] : (s[mid - 1] + s[mid]) / 2
}

/// Reader contract for historical HealthKit data. Implemented by
/// `HealthKitHistoryReader`; abstracted so synheart-core-swift can
/// depend on the shape without importing HealthKit and so tests can
/// fake the reads.
///
/// Both fetch methods bucket by **local wake-day** (the day the sleep
/// session ended) using the caller-supplied `timeZone`. The key `Date`
/// represents midnight at the start of that wake-day in the requested
/// zone. An empty map is a valid "no data" response — callers should
/// not treat it as an error.
public protocol HealthHistoryReader: AnyObject, Sendable {
    /// True when HealthKit is available and the host has been granted
    /// the read authorizations the reader needs.
    func isAvailable() async -> Bool

    func fetchSleepNights(
        start: Date,
        end: Date,
        timeZone: TimeZone
    ) async throws -> [Date: SleepNightSummary]

    func fetchOvernightPhysiology(
        start: Date,
        end: Date,
        timeZone: TimeZone
    ) async throws -> [Date: OvernightPhysiologySummary]
}
