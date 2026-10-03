import Darwin
import Foundation

struct RuntimeProcessIdentity: Equatable, Sendable {
    let executableBasename: String
    let startedAt: Date
}

protocol RuntimeProcessIdentityResolving: Sendable {
    func resolve(pid: pid_t) throws -> RuntimeProcessIdentity
}

enum RuntimeProcessIdentityError: Error, Equatable, Sendable {
    case invalidPID
    case pathUnavailable
    case processInfoUnavailable
}

struct SystemRuntimeProcessIdentityResolver: RuntimeProcessIdentityResolving {
    func resolve(pid: pid_t) throws -> RuntimeProcessIdentity {
        guard pid > 0 else { throw RuntimeProcessIdentityError.invalidPID }

        var pathBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let pathLength = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
        guard pathLength > 0 else { throw RuntimeProcessIdentityError.pathUnavailable }
        let path = String(cString: pathBuffer)
        let basename = URL(fileURLWithPath: path).lastPathComponent
        guard !basename.isEmpty else { throw RuntimeProcessIdentityError.pathUnavailable }

        var info = proc_bsdinfo()
        let expectedSize = Int32(MemoryLayout<proc_bsdinfo>.size)
        let actualSize = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, expectedSize)
        guard actualSize == expectedSize else {
            throw RuntimeProcessIdentityError.processInfoUnavailable
        }
        let startedAt = Date(
            timeIntervalSince1970: TimeInterval(info.pbi_start_tvsec)
                + TimeInterval(info.pbi_start_tvusec) / 1_000_000
        )
        return .init(executableBasename: basename, startedAt: startedAt)
    }
}
