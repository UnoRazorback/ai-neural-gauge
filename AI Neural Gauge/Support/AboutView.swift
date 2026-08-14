import AppKit
import SwiftUI

struct ClipboardItemSnapshot: Equatable {
    let representations: [String: Data]
}

@MainActor
protocol DiagnosticsPasteboard: AnyObject {
    func snapshot() -> [ClipboardItemSnapshot]?
    func replace(with string: String) -> Bool
    func restore(_ snapshot: [ClipboardItemSnapshot]) -> Bool
}

@MainActor
final class SystemDiagnosticsPasteboard: DiagnosticsPasteboard {
    private let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    func snapshot() -> [ClipboardItemSnapshot]? {
        var snapshot: [ClipboardItemSnapshot] = []
        for item in pasteboard.pasteboardItems ?? [] {
            var representations: [String: Data] = [:]
            for type in item.types {
                guard let data = item.data(forType: type) else { return nil }
                representations[type.rawValue] = data
            }
            snapshot.append(ClipboardItemSnapshot(representations: representations))
        }
        return snapshot
    }

    func replace(with string: String) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(string, forType: .string)
    }

    func restore(_ snapshot: [ClipboardItemSnapshot]) -> Bool {
        var items: [NSPasteboardItem] = []
        for snapshotItem in snapshot {
            let item = NSPasteboardItem()
            for (rawType, data) in snapshotItem.representations {
                guard item.setData(data, forType: NSPasteboard.PasteboardType(rawType)) else {
                    return false
                }
            }
            items.append(item)
        }
        pasteboard.clearContents()
        return items.isEmpty || pasteboard.writeObjects(items)
    }
}

enum DiagnosticsClipboardWriteResult: Equatable {
    case copied
    case currentClipboardUnavailable
    case writeFailedAndRestored
    case writeFailedAndRestoreFailed

    var userMessage: String {
        switch self {
        case .copied:
            "Diagnostics copied."
        case .currentClipboardUnavailable:
            "Diagnostics could not be copied because the current clipboard could not be safely preserved."
        case .writeFailedAndRestored:
            "Diagnostics could not be copied. Your previous clipboard contents were restored."
        case .writeFailedAndRestoreFailed:
            "Diagnostics could not be copied, and the previous clipboard contents could not be restored."
        }
    }
}

@MainActor
enum DiagnosticsClipboardWriter {
    static func write(
        _ report: String,
        to pasteboard: any DiagnosticsPasteboard
    ) -> DiagnosticsClipboardWriteResult {
        guard let previousContents = pasteboard.snapshot() else {
            return .currentClipboardUnavailable
        }
        guard pasteboard.replace(with: report) else {
            return pasteboard.restore(previousContents)
                ? .writeFailedAndRestored
                : .writeFailedAndRestoreFailed
        }
        return .copied
    }
}

@MainActor
struct AboutView: View {
    private enum Links {
        static let releases = URL(string: "https://github.com/UnoRazorback/ai-neural-gauge/releases")!
        static let feedback = URL(string: "https://github.com/UnoRazorback/ai-neural-gauge/issues/2")!
        static let privacy = URL(string: "https://github.com/UnoRazorback/ai-neural-gauge/blob/main/PRIVACY.md")!
    }

    let metadata: AppMetadata
    let diagnostics: () -> String
    private let pasteboard: any DiagnosticsPasteboard
    @State private var copyResult: DiagnosticsClipboardWriteResult?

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

                if let copyResult {
                    statusView(copyResult)
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func statusView(_ result: DiagnosticsClipboardWriteResult) -> some View {
        switch result {
        case .copied:
            Label(result.userMessage, systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        case .currentClipboardUnavailable, .writeFailedAndRestored, .writeFailedAndRestoreFailed:
            Label(result.userMessage, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
        }
    }

    private func copyDiagnostics() {
        let completeReport = diagnostics()
        copyResult = DiagnosticsClipboardWriter.write(completeReport, to: pasteboard)
    }

    private func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}
