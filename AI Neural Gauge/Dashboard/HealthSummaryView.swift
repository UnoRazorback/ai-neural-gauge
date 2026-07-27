import SwiftUI

struct HealthSummaryView: View {
    let state: GaugePresentationState
    let assessment: HealthAssessment
    let lastRefresh: Date?

    var body: some View {
        HStack(spacing: 20) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.blue, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "cpu")
                    .font(.system(size: 29, weight: .medium))
                    .foregroundStyle(.white)
                PulseTraceShape()
                    .stroke(.white, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                    .padding(10)
            }
            .frame(width: 72, height: 72)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(state.displayTitle)
                        .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                        .foregroundStyle(state.tint)
                    Image(systemName: state.systemImage)
                        .foregroundStyle(state.tint)
                    Spacer()
                    if let lastRefresh {
                        Text("Updated \(lastRefresh.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(explanation)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(state.tint.opacity(0.22), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(state.displayTitle). \(explanation)")
        .accessibilityIdentifier("dashboard.healthSummary")
    }

    private var explanation: String {
        if case .paused = state {
            return "Monitoring is paused. The dashboard is showing the last collected sample."
        }
        return assessment.primaryExplanation
    }
}

struct PulseTraceShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let midY = rect.midY
        let points: [CGPoint] = [
            CGPoint(x: rect.minX, y: midY),
            CGPoint(x: rect.minX + rect.width * 0.27, y: midY),
            CGPoint(x: rect.minX + rect.width * 0.37, y: midY - rect.height * 0.28),
            CGPoint(x: rect.minX + rect.width * 0.48, y: midY + rect.height * 0.32),
            CGPoint(x: rect.minX + rect.width * 0.59, y: midY - rect.height * 0.16),
            CGPoint(x: rect.minX + rect.width * 0.68, y: midY),
            CGPoint(x: rect.maxX, y: midY)
        ]
        path.move(to: points[0])
        for point in points.dropFirst() { path.addLine(to: point) }
        return path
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
