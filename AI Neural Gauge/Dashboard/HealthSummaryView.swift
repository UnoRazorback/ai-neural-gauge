import SwiftUI

struct HealthSummaryView: View {
    let health: SystemHealthPresentation
    let lastRefresh: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                Label(health.title, systemImage: symbol)
                    .dashboardSemanticFont(.title.weight(.semibold), fallbackPointSize: 22)
                    .foregroundStyle(tint)
                    .fixedSize(horizontal: false, vertical: true)
                Text(explanation)
                    .dashboardSemanticFont(.callout, fallbackPointSize: 12)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ProvenanceBadge(provenance: .macOSSampled)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(health.title). \(explanation). \(MetricProvenance.macOSSampled.accessibilityDescription)")
            .accessibilityIdentifier("dashboard.healthSummary")
            if let lastRefresh {
                Text("Updated \(lastRefresh.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.systemHealth")
    }

    private var explanation: String {
        "Memory pressure: \(health.memoryPressure.rawValue). Thermal: \(health.thermalState.displayTitle)."
    }

    private var tint: Color {
        if health.title == "System health unavailable" { return .secondary }
        if health.memoryPressure == .critical || health.thermalState == .critical { return .red }
        if health.memoryPressure == .warning || health.thermalState == .serious || health.thermalState == .fair { return .orange }
        return .green
    }

    private var symbol: String {
        if health.title == "System health unavailable" { return "questionmark.circle" }
        if health.memoryPressure != .normal || health.thermalState != .nominal { return "exclamationmark.triangle" }
        return "checkmark.circle"
    }
}

struct NeuralDialGeometry {
    let nodeCenters: [CGPoint]
    let hubCenter: CGPoint
    let needleEnd: CGPoint
    let arcCenter: CGPoint
    let arcRadius: CGFloat

    init(in rect: CGRect) {
        func point(x: CGFloat, y: CGFloat) -> CGPoint {
            CGPoint(
                x: rect.minX + rect.width * x / 48,
                y: rect.minY + rect.height * y / 48
            )
        }

        nodeCenters = [
            point(x: 7.5, y: 27.5),
            point(x: 14.2, y: 17.6),
            point(x: 24, y: 14),
            point(x: 33.8, y: 17.6),
            point(x: 40.5, y: 27.5)
        ]
        hubCenter = point(x: 24, y: 34)
        needleEnd = point(x: 34, y: 20)
        arcCenter = point(x: 24, y: 34)
        arcRadius = min(rect.width, rect.height) * 18 / 48
    }
}

private struct NeuralDialMark: View {
    var body: some View {
        GeometryReader { proxy in
            let rect = CGRect(origin: .zero, size: proxy.size)
            let geometry = NeuralDialGeometry(in: rect)
            let scale = min(rect.width, rect.height) / 48

            ZStack {
                Path { path in
                    path.addArc(
                        center: geometry.arcCenter,
                        radius: geometry.arcRadius,
                        startAngle: .degrees(180),
                        endAngle: .degrees(360),
                        clockwise: false
                    )
                }
                .stroke(
                    .white,
                    style: StrokeStyle(
                        lineWidth: 2.75 * scale,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )

                Path { path in
                    path.move(to: geometry.hubCenter)
                    path.addLine(to: geometry.needleEnd)
                }
                .stroke(.white, style: StrokeStyle(lineWidth: 3.5 * scale, lineCap: .round))

                ForEach(Array(geometry.nodeCenters.enumerated()), id: \.offset) { _, center in
                    Circle()
                        .fill(.white)
                        .frame(width: 6 * scale, height: 6 * scale)
                        .position(center)
                }

                Circle()
                    .fill(.white)
                    .frame(width: 7.5 * scale, height: 7.5 * scale)
                    .position(geometry.hubCenter)
            }
        }
    }
}

extension GaugePresentationState {
    var displayTitle: String {
        switch self {
        case .unavailable: "Unavailable"
        case .normal: "Normal"
        case .elevated: "Elevated"
        case .heavy: "Heavy"
        case .paused: "Paused"
        }
    }

    var systemImage: String {
        switch self {
        case .unavailable: "questionmark.circle"
        case .normal: "checkmark.circle.fill"
        case .elevated: "exclamationmark.triangle.fill"
        case .heavy: "exclamationmark.octagon.fill"
        case .paused: "pause.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .unavailable, .paused: .secondary
        case .normal: .green
        case .elevated: .orange
        case .heavy: .red
        }
    }
}

extension ThermalState {
    var displayTitle: String {
        switch self {
        case .nominal: "Cool"
        case .fair: "Warm"
        case .serious: "Hot"
        case .critical: "Critical heat"
        case .unavailable: "Thermal unknown"
        }
    }
}
