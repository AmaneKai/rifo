import CoreGraphics
import Darwin

// Names this boot and login. The window server numbers windows from the start again after
// either, so window ids saved under another name belong to other windows.
enum LoginSession {
    private static let bootIDName = "kern.bootsessionuuid"
    // In the window server's session dictionary; a new one for every login.
    private static let loginIDKey = "CGSSessionUniqueSessionUUID"
    private static let auditIDKey = "kCGSSessionAuditIDKey"

    static var id: String {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return id(bootID: bootID, session: session, uid: getuid())
    }

    // Prefer CGSSessionUniqueSessionUUID; fall back through audit session ID and console set
    // (both per-login in WindowServer) and finally uid when WindowServer keys are unavailable.
    static func id(bootID: String, session: [String: Any]?, uid: uid_t = getuid()) -> String {
        let login = sessionIdentifier(from: session, uid: uid)
        return bootID + "/" + login
    }

    private static func sessionIdentifier(from session: [String: Any]?, uid: uid_t) -> String {
        if let uuid = session?[loginIDKey] as? String, !uuid.isEmpty {
            return uuid
        }
        if let audit = session?[auditIDKey] as? Int {
            return "audit:\(audit)"
        }
        if let console = session?[kCGSessionConsoleSetKey as String] as? Int {
            return "console:\(console)"
        }
        return "uid:\(uid)"
    }

    private static var bootID: String {
        var size = 0
        guard sysctlbyname(bootIDName, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(bootIDName, &buffer, &size, nil, 0) == 0 else { return "" }
        return String(cString: buffer)
    }
}
