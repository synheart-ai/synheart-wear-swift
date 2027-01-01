// SPDX-License-Identifier: Apache-2.0

import Foundation

enum SleepKind {
    case asleep, light, deep, rem, awake, inBed

    var isAsleep: Bool { self != .awake && self != .inBed }
}

/// One recorded stretch of a night.
struct SleepSegment {
    let kind: SleepKind
    let start: Date
    let end: Date

    var minutes: Double { end.timeIntervalSince(start) / 60 }
}

/// Sleep less than this far apart is one night.
private let nightGap: TimeInterval = 90 * 60

/// Splits `segments` into nights, each in start order.
func groupIntoNights(_ segments: [SleepSegment]) -> [SleepNight] {
    var nights: [SleepNight] = []
    for segment in segments.filter({ $0.end > $0.start }).sorted(by: { $0.start < $1.start }) {
        if let last = nights.last, segment.start.timeIntervalSince(last.end) <= nightGap {
            nights[nights.count - 1].add(segment)
        } else {
            nights.append(SleepNight(first: segment))
        }
    }
    return nights
}

/// Summarizes the longest night per wake day in `timeZone`.
func summarizeSleepNights(_ segments: [SleepSegment], timeZone: TimeZone) -> [Date: SleepNightSummary] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    return Dictionary(
        groupIntoNights(segments).map { (calendar.startOfDay(for: $0.end), $0.summary) },
        uniquingKeysWith: { $1.totalAsleepMinutes > $0.totalAsleepMinutes ? $1 : $0 }
    )
}

struct SleepNight {
    private(set) var segments: [SleepSegment]
    private(set) var end: Date

    init(first: SleepSegment) {
        segments = [first]
        end = first.end
    }

    mutating func add(_ segment: SleepSegment) {
        segments.append(segment)
        end = max(end, segment.end)
    }

    var summary: SleepNightSummary {
        let start = segments[0].start
        let light = minutes(.light), deep = minutes(.deep), rem = minutes(.rem)
        let staged = light + deep + rem
        let asleep = segments.filter { $0.kind.isAsleep }
        let firstSleep = asleep.first?.start
        return SleepNightSummary(
            totalAsleepMinutes: staged > 0 ? staged : unstagedMinutes,
            deepMinutes: deep > 0 ? deep : nil,
            remMinutes: rem > 0 ? rem : nil,
            lightMinutes: light > 0 ? light : nil,
            awakeMinutes: minutes(.awake),
            sleepLatencyMinutes: firstSleep.flatMap { $0 > start ? $0.timeIntervalSince(start) / 60 : nil },
            sleepStart: firstSleep ?? start,
            sleepEnd: asleep.map(\.end).max() ?? end
        )
    }

    private func minutes(_ kind: SleepKind) -> Double {
        segments.filter { $0.kind == kind }.reduce(0) { $0 + $1.minutes }
    }

    /// Time recorded as asleep without a stage, counted once where two sources overlap.
    private var unstagedMinutes: Double {
        var total = 0.0
        var until = Date.distantPast
        for segment in segments where segment.kind == .asleep && segment.end > until {
            total += segment.end.timeIntervalSince(max(segment.start, until)) / 60
            until = segment.end
        }
        return total
    }
}
