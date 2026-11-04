import Charts
import SwiftUI

struct TrendChartView: View {
    enum Metric {
        case cpu
        case memory
    }

    let title: String
    let metric: Metric
    let samples: [HistorySample]
    let tint: Color
    let provenance: MetricProvenance
    var periodLabel: String = "Last two minutes"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text(periodLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ProvenanceBadge(provenance: provenance)
                }
                Spacer()
                Text(latestValue)
                    .font(.system(.headline, design: .monospaced))
                    .monospacedDigit()
            }

            if samples.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("Waiting for samples")
                        .font(.headline)
                    Text("The trace appears after monitoring collects data.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 150)
                .accessibilityElement(children: .combine)
            } else {
                Chart(samples, id: \.timestamp) { sample in
                    AreaMark(
                        x: .value("Time", sample.timestamp),
                        y: .value(title, value(for: sample))
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [tint.opacity(0.28), tint.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Time", sample.timestamp),
                        y: .value(title, value(for: sample))
                    )
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.catmullRom)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) {
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.minute().second())
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4))
                }
                .frame(height: 170)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(accessibilitySummary)
            }
        }
        .instrumentPanel()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(provenance.accessibilityDescription)")
        .accessibilityValue("\(latestValue). \(accessibilitySummary)")
    }

    private var latestValue: String {
        guard let sample = samples.last else { return "--" }
        return switch metric {
        case .cpu: GaugeFormatter.percent(sample.cpuPercent)
        case .memory: GaugeFormatter.memory(sample.memoryBytes)
        }
    }

    private var accessibilitySummary: String {
        guard let first = samples.first, let last = samples.last else { return "No samples" }
        let start: String
        let end: String
        switch metric {
        case .cpu:
            start = GaugeFormatter.percent(first.cpuPercent)
            end = GaugeFormatter.percent(last.cpuPercent)
        case .memory:
            start = GaugeFormatter.memory(first.memoryBytes)
            end = GaugeFormatter.memory(last.memoryBytes)
        }
        return "\(samples.count) samples, from \(start) to \(end)"
    }

    private func value(for sample: HistorySample) -> Double {
        switch metric {
        case .cpu: sample.cpuPercent
        case .memory: Double(sample.memoryBytes) / 1_000_000_000
        }
    }
}
