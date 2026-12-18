// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation

/// One value at one moment (a share price or the player's net worth).
/// Stored compactly as `[seconds since 1970, value]` in the save file.
public struct PricePoint: Hashable, Sendable, Codable {
    public var date: Date
    public var value: Double

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        date = Date(timeIntervalSince1970: try container.decode(Double.self))
        value = try container.decode(Double.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(date.timeIntervalSince1970.rounded())
        try container.encode(value)
    }
}

/// Two resolutions of the same series:
/// - `recent`: every tick (a few seconds apart), the last few minutes
/// - `history`: one point per minute, up to 24 hours
public struct PriceSeries: Codable, Sendable, Equatable {
    public private(set) var recent: [PricePoint] = []
    public private(set) var history: [PricePoint] = []

    public init(recent: [PricePoint] = [], history: [PricePoint] = []) {
        self.recent = recent
        self.history = history
    }

    mutating func appendTick(_ point: PricePoint, limit: Int) {
        recent.append(point)
        if recent.count > limit {
            recent.removeFirst(recent.count - limit)
        }
    }

    mutating func appendMinute(_ point: PricePoint, limit: Int) {
        history.append(point)
        if history.count > limit {
            history.removeFirst(history.count - limit)
        }
    }

    mutating func clearRecent() {
        recent.removeAll()
    }

    /// All points at or after `since`, oldest first. Minute points are used
    /// where no tick points exist, so every time range has data.
    public func points(since: Date) -> [PricePoint] {
        let firstRecent = recent.first?.date ?? .distantFuture
        var result = history.filter { $0.date >= since && $0.date < firstRecent }
        result.append(contentsOf: recent.filter { $0.date >= since })
        return result
    }

    /// The oldest known point at or after `date`.
    public func firstPoint(since date: Date) -> PricePoint? {
        let firstRecent = recent.first?.date ?? .distantFuture
        if let point = history.first(where: { $0.date >= date && $0.date < firstRecent }) {
            return point
        }
        return recent.first(where: { $0.date >= date })
    }

    public var latest: PricePoint? {
        switch (history.last, recent.last) {
        case let (minute?, tick?): return tick.date >= minute.date ? tick : minute
        case let (minute?, nil): return minute
        case let (nil, tick?): return tick
        case (nil, nil): return nil
        }
    }
}

public enum SeriesSampling {
    /// Reduces a long series to at most `maxCount` points for drawing.
    /// The first and last point are always kept, so the chart starts and ends
    /// at the correct values.
    public static func downsample(_ points: [PricePoint], maxCount: Int) -> [PricePoint] {
        guard maxCount >= 2, points.count > maxCount else { return points }
        let step = Double(points.count - 1) / Double(maxCount - 1)
        var result: [PricePoint] = []
        result.reserveCapacity(maxCount)
        for index in 0..<maxCount {
            let position = Int((Double(index) * step).rounded())
            result.append(points[min(position, points.count - 1)])
        }
        result[result.count - 1] = points[points.count - 1]
        return result
    }
}

/// Price change between a reference value and the current value.
public struct PriceChange: Equatable, Sendable {
    public let absolute: Double
    /// Fraction: 0.05 means +5 %.
    public let relative: Double

    public init(from reference: Double, to current: Double) {
        absolute = current - reference
        relative = reference > 0 ? (current - reference) / reference : 0
    }

    public var isGain: Bool { absolute > 0.0049 }
    public var isLoss: Bool { absolute < -0.0049 }
}
