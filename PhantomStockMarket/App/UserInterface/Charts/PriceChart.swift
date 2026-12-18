// SPDX-License-Identifier: GPL-2.0-or-later
//
// Interactive line chart (Swift Charts). Drag a finger across the chart to
// read the value at any moment.

import Charts
import StockMarketKit
import SwiftUI

enum ChartRange: String, CaseIterable, Identifiable {
    case live, hour, sixHours, day

    var id: String { rawValue }

    var title: String {
        switch self {
        case .live: return "10 Min"
        case .hour: return "1 Std"
        case .sixHours: return "6 Std"
        case .day: return "24 Std"
        }
    }

    var interval: TimeInterval {
        switch self {
        case .live: return 600
        case .hour: return 3600
        case .sixHours: return 6 * 3600
        case .day: return 86_400
        }
    }
}

/// Segmented control with a sliding capsule.
struct RangePicker: View {
    @Binding var selection: ChartRange
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ChartRange.allCases) { range in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        selection = range
                    }
                } label: {
                    Text(range.title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(selection == range ? Color.black : SMColor.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background {
                            if selection == range {
                                Capsule()
                                    .fill(SMColor.accent)
                                    .matchedGeometryEffect(id: "range", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == range ? .isSelected : [])
                .accessibilityIdentifier("range.\(range.rawValue)")
            }
        }
        .padding(3)
        .background(Capsule().fill(SMColor.surfaceElevated))
        .overlay(Capsule().strokeBorder(SMColor.stroke, lineWidth: 1))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

struct PriceChart: View {
    let points: [PricePoint]
    var tint: Color
    var height: CGFloat = 220
    /// The point under the finger, nil when not touching.
    @Binding var selection: PricePoint?

    @State private var selectedDate: Date?

    private var drawn: [PricePoint] {
        SeriesSampling.downsample(points, maxCount: 220)
    }

    var body: some View {
        let data = drawn
        let values = data.map(\.value)
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let padding = max((high - low) * 0.12, high * 0.002, 0.01)
        let lower = max(0, low - padding)
        let upper = high + padding

        Chart {
            ForEach(Array(data.enumerated()), id: \.offset) { _, point in
                AreaMark(
                    x: .value("Zeit", point.date),
                    yStart: .value("Basis", lower),
                    yEnd: .value("Wert", point.value)
                )
                .foregroundStyle(SMGradient.chartFill(tint))
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("Zeit", point.date),
                    y: .value("Wert", point.value)
                )
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
            }

            if let selection {
                RuleMark(x: .value("Zeit", selection.date))
                    .foregroundStyle(SMColor.textSecondary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                PointMark(
                    x: .value("Zeit", selection.date),
                    y: .value("Wert", selection.value)
                )
                .symbolSize(90)
                .foregroundStyle(tint)
            } else if let last = data.last {
                PointMark(
                    x: .value("Zeit", last.date),
                    y: .value("Wert", last.value)
                )
                .symbolSize(40)
                .foregroundStyle(tint)
            }
        }
        .chartYScale(domain: lower...upper)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(SMColor.stroke)
                AxisValueLabel(format: .dateTime.hour().minute())
                    .foregroundStyle(SMColor.textTertiary)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(SMColor.stroke)
                AxisValueLabel()
                    .foregroundStyle(SMColor.textTertiary)
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: height)
        .onChange(of: selectedDate) { _, date in
            selection = date.flatMap { nearest(to: $0, in: data) }
        }
        .sensoryFeedback(.selection, trigger: selection?.date)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary(data))
    }

    private func nearest(to date: Date, in data: [PricePoint]) -> PricePoint? {
        data.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }

    private func accessibilitySummary(_ data: [PricePoint]) -> String {
        guard let first = data.first, let last = data.last else { return "Keine Daten" }
        return "Verlauf von \(Fmt.money(first.value)) auf \(Fmt.money(last.value))"
    }
}

/// Small chart without axes for list rows.
struct Sparkline: View {
    let points: [PricePoint]
    var tint: Color

    var body: some View {
        let data = SeriesSampling.downsample(points, maxCount: 48)
        let values = data.map(\.value)
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let pad = max((high - low) * 0.1, 0.01)
        Chart {
            ForEach(Array(data.enumerated()), id: \.offset) { _, point in
                LineMark(x: .value("Zeit", point.date), y: .value("Wert", point.value))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .interpolationMethod(.monotone)
                AreaMark(x: .value("Zeit", point.date), yStart: .value("Basis", low - pad), yEnd: .value("Wert", point.value))
                    .foregroundStyle(SMGradient.chartFill(tint))
                    .interpolationMethod(.monotone)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: (low - pad)...(high + pad))
        .chartLegend(.hidden)
        .accessibilityHidden(true)
    }
}
