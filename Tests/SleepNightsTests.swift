import XCTest
@testable import SynheartWear

final class SleepNightsTests: XCTestCase {
    private let zone = TimeZone(identifier: "Africa/Nairobi")!

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        DateComponents(
            calendar: Calendar(identifier: .gregorian), timeZone: zone,
            year: 2026, month: 10, day: day, hour: hour, minute: minute
        ).date!
    }

    private func seg(_ kind: SleepKind, _ start: Date, _ end: Date) -> SleepSegment {
        SleepSegment(kind: kind, start: start, end: end)
    }

    private var night: [SleepSegment] {
        [
            seg(.light, at(28, 23), at(29, 1)),
            seg(.deep, at(29, 1), at(29, 3)),
            seg(.awake, at(29, 3), at(29, 3, 20)),
            seg(.rem, at(29, 3, 20), at(29, 7)),
        ]
    }

    private func only(_ segments: [SleepSegment]) throws -> SleepNightSummary {
        try XCTUnwrap(summarizeSleepNights(segments, timeZone: zone)[at(29, 0)])
    }

    func testANightAcrossMidnightStaysWholeOnItsWakeDay() {
        XCTAssertEqual(summarizeSleepNights(night, timeZone: zone), [
            at(29, 0): SleepNightSummary(
                totalAsleepMinutes: 460, deepMinutes: 120, remMinutes: 220, lightMinutes: 120,
                awakeMinutes: 20, sleepLatencyMinutes: nil, sleepStart: at(28, 23), sleepEnd: at(29, 7)
            ),
        ])
    }

    func testANapDoesNotAddToTheNight() throws {
        let summary = try only(night + [seg(.light, at(29, 14), at(29, 14, 40))])
        XCTAssertEqual(summary.totalAsleepMinutes, 460)
        XCTAssertEqual(summary.sleepEnd, at(29, 7))
    }

    func testInBedTimeIsNotSleep() throws {
        let alone = try only([seg(.inBed, at(28, 23), at(29, 7))])
        XCTAssertEqual(alone.totalAsleepMinutes, 0)
        XCTAssertEqual(alone.sleepStart, at(28, 23))
        let around = try only([seg(.inBed, at(28, 22, 30), at(29, 6, 30)), seg(.asleep, at(28, 23), at(29, 6))])
        XCTAssertEqual(around.totalAsleepMinutes, 420)
        XCTAssertEqual(around.sleepLatencyMinutes, 30)
    }

    func testTwoSourcesForOneNightCountItOnce() throws {
        let summary = try only([seg(.asleep, at(28, 23), at(29, 3)), seg(.asleep, at(29, 2), at(29, 6))])
        XCTAssertEqual(summary.totalAsleepMinutes, 420)
    }

    func testStagesWinOverUnstagedSleep() throws {
        XCTAssertEqual(try only(night + [seg(.asleep, at(28, 23), at(29, 7))]).totalAsleepMinutes, 460)
    }

    func testAGapBetweenSleepIsNotCounted() throws {
        let summary = try only([seg(.asleep, at(28, 23), at(29, 2)), seg(.asleep, at(29, 2, 30), at(29, 7))])
        XCTAssertEqual(summary.totalAsleepMinutes, 450)
    }

    func testHeartRateBeforeMidnightCountsForTheWakeDay() {
        let out = summarizeOvernight(
            windows: [
                SleepWindow(start: at(28, 22), end: at(28, 23), nightEnd: at(29, 6)),
                SleepWindow(start: at(28, 23), end: at(29, 6), nightEnd: at(29, 6)),
            ],
            heartRate: [(at(28, 22, 30), 60), (at(29, 2), 50)],
            hrvSdnn: [], restingHeartRate: [], timeZone: zone
        )
        XCTAssertEqual(Array(out.keys), [at(29, 0)])
        XCTAssertEqual(out[at(29, 0)]?.overnightHrBpm, 55)
    }
}
