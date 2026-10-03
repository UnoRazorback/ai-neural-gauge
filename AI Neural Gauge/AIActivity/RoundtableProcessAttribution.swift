import Darwin
import Foundation

enum RoundtableProcessAttribution {
    static func relabel(
        processes: [ClassifiedProcess],
        records: [AIActivityRecord],
        resolver: any RuntimeProcessIdentityResolving
    ) -> [ClassifiedProcess] {
        let eligible = records.filter {
            $0.state == .active
                && $0.route == .onDeviceLoopback
                && $0.runtimePID != nil
                && $0.runtimeStartedAt != nil
        }
        let recordsByPID = Dictionary(grouping: eligible, by: { $0.runtimePID! })

        return processes.map { process in
            guard let candidates = recordsByPID[process.record.pid],
                  candidates.count == 1,
                  let record = candidates.first,
                  let recordedStart = record.runtimeStartedAt,
                  let identity = try? resolver.resolve(pid: pid_t(process.record.pid)),
                  identity.executableBasename == "llama-server",
                  sameWholeSecond(identity.startedAt, recordedStart)
            else {
                return process
            }
            return process.relabeling(
                rootName: "AI Roundtable · \(displayName(record.participant))",
                reason: "Verified AI Roundtable runtime"
            )
        }
    }

    private static func sameWholeSecond(_ lhs: Date, _ rhs: Date) -> Bool {
        floor(lhs.timeIntervalSince1970) == floor(rhs.timeIntervalSince1970)
    }

    private static func displayName(_ participant: RoundtableParticipant) -> String {
        switch participant {
        case .gemma: "Gemma"
        case .gptOSS: "GPT-OSS"
        case .fable: "Fable"
        }
    }
}
