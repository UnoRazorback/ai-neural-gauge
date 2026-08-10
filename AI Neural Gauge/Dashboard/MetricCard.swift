import SwiftUI

struct MetricCard: View {
    let title: String
    let value: String
    let detail: String?
    let systemImage: String
    let tint: Color
    let provenance: MetricProvenance

    init(
        _ title: String,
        value: String,
        detail: String? = nil,
        systemImage: String,
        tint: Color = .accentColor,
        provenance: MetricProvenance
    ) {
        self.title = title
        self.value = value
        self.detail = detail
        self.systemImage = systemImage
        self.tint = tint
        self.provenance = provenance
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                    ProvenanceBadge(provenance: provenance)
                }
                Spacer()
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
            }
            Text(value)
                .font(.system(.title2, design: .monospaced, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
        .instrumentPanel()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value), \(provenance.accessibilityDescription)\(detail.map { ", \($0)" } ?? "")")
        .accessibilityIdentifier("dashboard.metric.\(title)")
    }
}

struct ProvenanceBadge: View {
    let provenance: MetricProvenance

    var body: some View {
        Text(provenance.title)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .help(provenance.helpText)
            .accessibilityLabel(provenance.accessibilityDescription)
    }
}

extension View {
    func instrumentPanel() -> some View {
        padding(16)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.secondary.opacity(0.16), lineWidth: 1)
            }
    }
}
