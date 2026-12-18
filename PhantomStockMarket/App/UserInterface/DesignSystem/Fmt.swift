// SPDX-License-Identifier: GPL-2.0-or-later
//
// Number and date formatting (German style: 10.000,00 $, +2,35 %).

import Foundation

enum Fmt {
    private static let locale = Locale(identifier: "de_DE")

    private static let moneyFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    private static let compactFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    private static let percentFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    /// "10.000,00 $"
    static func money(_ value: Double) -> String {
        let text = moneyFormatter.string(from: NSNumber(value: abs(value))) ?? "0,00"
        return (value < -0.0049 ? "−" : "") + text + " $"
    }

    /// "+1.234,56 $" / "−12,30 $"
    static func signedMoney(_ value: Double) -> String {
        let text = moneyFormatter.string(from: NSNumber(value: abs(value))) ?? "0,00"
        return sign(value, threshold: 0.0049) + text + " $"
    }

    /// "10.000 $"
    static func wholeMoney(_ value: Double) -> String {
        (compactFormatter.string(from: NSNumber(value: value.rounded())) ?? "0") + " $"
    }

    /// Fraction to signed percent: 0.0235 → "+2,35 %"
    static func percent(_ fraction: Double) -> String {
        let text = percentFormatter.string(from: NSNumber(value: abs(fraction * 100))) ?? "0,00"
        return sign(fraction, threshold: 0.00005) + text + " %"
    }

    static func shares(_ count: Int) -> String {
        (compactFormatter.string(from: NSNumber(value: count)) ?? "\(count)") + (count == 1 ? " Aktie" : " Aktien")
    }

    static func number(_ count: Int) -> String {
        compactFormatter.string(from: NSNumber(value: count)) ?? "\(count)"
    }

    private static func sign(_ value: Double, threshold: Double) -> String {
        if value > threshold { return "+" }
        if value < -threshold { return "−" }
        return ""
    }

    static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
    }

    static func timeWithSeconds(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .standard).locale(locale))
    }

    static func dateTime(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale))
    }

    static func day(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Heute" }
        if Calendar.current.isDateInYesterday(date) { return "Gestern" }
        return date.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(locale))
    }

    static func relative(_ date: Date, now: Date = Date()) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "gerade eben" }
        if seconds < 3600 { return "vor \(Int(seconds / 60)) Min." }
        if seconds < 86_400 { return "vor \(Int(seconds / 3600)) Std." }
        return dateTime(date)
    }
}
