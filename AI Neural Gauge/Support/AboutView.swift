import AppKit
import SwiftUI

struct ClipboardItemSnapshot: Equatable {
    let representations: [String: Data]
}

@MainActor
protocol DiagnosticsPasteboard: AnyObject {
    func snapshot() -> [ClipboardItemSnapshot]
    func replace(with string: String) -> Bool
    func restore(_ snapshot: [ClipboardItemSnapshot])
}

@MainActor
final class SystemDiagnosticsPasteboard: DiagnosticsPasteboard {
    private let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    func snapshot() -> [ClipboardItemSnapshot] {
        (pasteboard.pasteboardItems ?? []).map { item in
            let representations = Dictionary(uniqueKeysWithValues: item.types.compactMap { type in
                item.data(forType: type).map { (type.rawValue, $0) }
            })
            return ClipboardItemSnapshot(representations: representations)
        }
    }

    func replace(with string: String) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(string, forType: .string)
    }

    func restore(_ snapshot: [ClipboardItemSnapshot]) {
        pasteboard.clearContents()
        let items = snapshot.map { snapshotItem in
            let item = NSPasteboardItem()
            for (rawType, data) in snapshotItem.representations {
                item.setData(data, forType: NSPasteboard.PasteboardType(rawType))
            }
            return item
        }
        if !items.isEmpty {
            _ = pasteboard.writeObjects(items)
        }
    }
}

@MainActor
enum DiagnosticsClipboardWriter {
    static func write(_ report: String, to pasteboard: any DiagnosticsPasteboard) -> Bool {
        let previousContents = pasteboard.snapshot()
        guard pasteboard.replace(with: report) else {
            pasteboard.restore(previousContents)
            return false
        }
        return true
    }
}

@MainActor
struct AboutView: View {
    enum CopyStatus: Equatable {
        case copied
        case failed(String)
    }

    private enum Links {
        static let releases = URL(string: "https://github.com/UnoRazorback/ai-neural-gauge/releases")!
        static let feedback = URL(string: "https://github.com/UnoRazorback/ai-neural-gauge/issues/2")!
        static let privacy = URL(string: "https://github.com/UnoRazorback/ai-neural-gauge/blob/main/PRIVACY.md")!
    }

    let metadata: AppMetadata
    let diagnostics: () -> String
    private let pasteboard: any DiagnosticsPasteboard
    @State private var copyStatus: CopyStatus?

    init(
        metadata: AppMetadata,
        diagnostics: @escaping () -> String,
        pasteboard: (any DiagnosticsPasteboard)? = nil
    ) {
        self.metadata = metadata
        self.diagnostics = diagnostics
        self.pasteboard = pasteboard ?? SystemDiagnosticsPasteboard()
    }

    var body: some View {
        Form {
            Section {
                HStack(alignment: .center, spacing: 16) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 72, height: 72)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("AI Neural Gauge")
                            .font(.title2.weight(.semibold))
                            .accessibilityIdentifier("settings.about")
                        Text(metadata.versionDisplay)
                            .font(.system(.body, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("about.version")
                        Text("A local-first macOS utility for understanding AI workload pressure.")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Privacy") {
                Text("Monitoring stays on this Mac. AI Neural Gauge has no analytics, advertising, cloud sync, or remote telemetry.")
                Text("Copied diagnostics use an allowlist and exclude prompts, transcripts, filenames, paths, model names, and URLs.")
                    .foregroundStyle(.secondary)
            }

            Section("Support") {
                Button("View Releases") { open(Links.releases) }
                Button("Open Beta Feedback") { open(Links.feedback) }
                Button("Read Privacy Details") { open(Links.privacy) }
            }

            Section("Diagnostics") {
                Text("Review the copied text before sharing it.")
                    .foregroundStyle(.secondary)
                Button("Copy Diagnostics") {
                    copyDiagnostics()
                }
                .accessibilityIdentifier("about.copyDiagnostics")

                if let copyStatus {
                    statusView(copyStatus)
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func statusView(_ status: CopyStatus) -> some View {
        switch status {
        case .copied:
            Label("Diagnostics copied.", systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        case let .failed(message):
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
        }
    }

    private func copyDiagnostics() {
        let completeReport = diagnostics()
        copyStatus = DiagnosticsClipboardWriter.write(completeReport, to: pasteboard)
            ? .copied
            : .failed("Diagnostics could not be copied. Your previous clipboard contents were restored.")
    }

    private func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}
