import Foundation

public enum TelemetryStatus: String, Equatable, Sendable { case available, unavailable }

public struct GpuTelemetry: Equatable, Sendable {
    public let status: TelemetryStatus
    public let statusDetail: String
    public let deviceUtilizationPercent: Double?
    public let rendererUtilizationPercent: Double?
    public let tilerUtilizationPercent: Double?
    public let gpuCoreCount: Int?
    public let lastSubmissionPID: Int?
    public let inUseMemoryBytes: Int64?
    public let modelName: String?

    public init(status: TelemetryStatus, statusDetail: String, deviceUtilizationPercent: Double?, rendererUtilizationPercent: Double?, tilerUtilizationPercent: Double?, gpuCoreCount: Int?, lastSubmissionPID: Int?, inUseMemoryBytes: Int64?, modelName: String?) {
        self.status = status; self.statusDetail = statusDetail; self.deviceUtilizationPercent = deviceUtilizationPercent; self.rendererUtilizationPercent = rendererUtilizationPercent; self.tilerUtilizationPercent = tilerUtilizationPercent; self.gpuCoreCount = gpuCoreCount; self.lastSubmissionPID = lastSubmissionPID; self.inUseMemoryBytes = inUseMemoryBytes; self.modelName = modelName
    }

    public static func unavailable(_ detail: String) -> GpuTelemetry {
        GpuTelemetry(status: .unavailable, statusDetail: detail, deviceUtilizationPercent: nil, rendererUtilizationPercent: nil, tilerUtilizationPercent: nil, gpuCoreCount: nil, lastSubmissionPID: nil, inUseMemoryBytes: nil, modelName: nil)
    }
}

public enum GpuTelemetryParser {
    public static func parse(_ output: String) -> GpuTelemetry {
        let device = doubleValue(named: "Device Utilization %", in: output)
        let renderer = doubleValue(named: "Renderer Utilization %", in: output)
        let tiler = doubleValue(named: "Tiler Utilization %", in: output)
        let coreCount = intValue(named: "gpu-core-count", in: output)
        guard device != nil || renderer != nil || tiler != nil || coreCount != nil else { return .unavailable("GPU telemetry not found in ioreg output") }
        return GpuTelemetry(status: .available, statusDetail: "System GPU telemetry from ioreg", deviceUtilizationPercent: device, rendererUtilizationPercent: renderer, tilerUtilizationPercent: tiler, gpuCoreCount: coreCount, lastSubmissionPID: intValue(named: "fLastSubmissionPID", in: output), inUseMemoryBytes: int64Value(named: "In use system memory", in: output), modelName: stringValue(named: "model", in: output))
    }

    private static func doubleValue(named name: String, in text: String) -> Double? { numberString(named: name, in: text).flatMap(Double.init) }
    private static func intValue(named name: String, in text: String) -> Int? { numberString(named: name, in: text).flatMap(Int.init) }
    private static func int64Value(named name: String, in text: String) -> Int64? { numberString(named: name, in: text).flatMap(Int64.init) }
    private static func numberString(named name: String, in text: String) -> String? { firstCapture(pattern: #""# + NSRegularExpression.escapedPattern(for: name) + #""\s*=\s*([0-9]+(?:\.[0-9]+)?)"#, in: text) }
    private static func stringValue(named name: String, in text: String) -> String? { firstCapture(pattern: #""# + NSRegularExpression.escapedPattern(for: name) + #""\s*=\s*"([^"]+)""#, in: text) }
    private static func firstCapture(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range), let capture = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[capture])
    }
}

public struct GpuSampler: Sendable {
    private let commandRunner: @Sendable ([String]) throws -> String
    public init() { commandRunner = Self.runCommand(_:) }
    public init(commandRunner: @escaping @Sendable ([String]) throws -> String) { self.commandRunner = commandRunner }
    public func sample() -> GpuTelemetry { sampleResult().value }
    public func sampleResult() -> SampleResult<GpuTelemetry> {
        do { return .success(GpuTelemetryParser.parse(try commandRunner(["/usr/sbin/ioreg", "-r", "-d", "1", "-c", "IOAccelerator"]))) }
        catch { return .failure(source: .gpu, message: "GPU telemetry failed: \(error.localizedDescription)", fallback: .unavailable("GPU telemetry command failed.")) }
    }
    private static func runCommand(_ arguments: [String]) throws -> String {
        guard let executable = arguments.first else { return "" }
        let process = Process(); process.executableURL = URL(fileURLWithPath: executable); process.arguments = Array(arguments.dropFirst())
        let output = Pipe(); let error = Pipe(); process.standardOutput = output; process.standardError = error
        try process.run()
        let outputData = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = error.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw SamplingCommandError.failed((String(data: errorData, encoding: .utf8) ?? "exit \(process.terminationStatus)").trimmingCharacters(in: .whitespacesAndNewlines)) }
        return String(data: outputData, encoding: .utf8) ?? ""
    }
}
