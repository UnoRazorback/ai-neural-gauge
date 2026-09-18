import SwiftUI

struct ProcessGroupsView: View {
    let groups: [AppGroup]
    let processMetricAvailability: ProcessMetricAvailability
    @State private var expandedGroups = Set<String>()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DashboardSectionHeading(
                title: "AI application groups",
                detail: groupCountDetail
            )

            if case .stale = processMetricAvailability {
                Label("Showing groups from the last usable process sample.", systemImage: "clock.badge.exclamationmark")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if case .unavailable = processMetricAvailability {
                Label(OperationalStatusPresentation.unavailableProcessMetrics, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                    .instrumentPanel()
            } else if groups.isEmpty {
                Label(
                    processMetricAvailability == .available
                        ? "No classified AI processes are active."
                        : "No classified AI processes were in the last usable sample.",
                    systemImage: "moon.zzz"
                )
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                    .instrumentPanel()
            } else {
                VStack(spacing: 8) {
                    ForEach(groups) { group in
                        DisclosureGroup(isExpanded: expansionBinding(for: group.id)) {
                            VStack(spacing: 0) {
                                ForEach(group.processes) { process in
                                    processRow(process)
                                    if process.id != group.processes.last?.id { Divider() }
                                }
                            }
                            .padding(.top, 10)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "square.stack.3d.up.fill")
                                    .foregroundStyle(Color.accentColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(group.name)
                                        .font(.headline)
                                    Text("\(group.processCount) \(group.processCount == 1 ? "process" : "processes")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                metric(GaugeFormatter.percent(group.totalCPUPercent), label: "CPU core-equivalents")
                                metric(GaugeFormatter.memory(group.totalMemoryBytes), label: "memory")
                            }
                        }
                        .padding(14)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityLabel("\(group.name), \(group.processCount) processes, \(GaugeFormatter.percent(group.totalCPUPercent)) CPU core-equivalents, \(GaugeFormatter.memory(group.totalMemoryBytes)) memory")
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.processGroups")
    }

    private var groupCountDetail: String {
        switch processMetricAvailability {
        case .available:
            "\(groups.count) active \(groups.count == 1 ? "group" : "groups")"
        case .stale:
            "\(groups.count) cached \(groups.count == 1 ? "group" : "groups")"
        case .unavailable:
            "Current groups unavailable"
        }
    }

    private func expansionBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { expandedGroups.contains(id) },
            set: { isExpanded in
                if isExpanded { expandedGroups.insert(id) } else { expandedGroups.remove(id) }
            }
        )
    }

    private func processRow(_ process: ClassifiedProcess) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(process.record.commandName)
                    .font(.callout.weight(.medium))
                Text("PID \(process.record.pid) · \(process.confidence.rawValue)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            metric(GaugeFormatter.percent(process.record.cpuPercent), label: "per-core CPU")
            metric(GaugeFormatter.memory(process.record.memoryBytes), label: "memory")
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func metric(_ value: String, label: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(value)
                .font(.system(.callout, design: .monospaced, weight: .medium))
                .monospacedDigit()
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 62, alignment: .trailing)
    }
}

struct DashboardSectionHeading: View {
    let title: String
    let detail: String?

    init(title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title2.weight(.semibold))
            Spacer()
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
