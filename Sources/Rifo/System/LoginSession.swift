import CoreGraphics
import Darwin

// Names this boot and login. The window server numbers windows from the start again after
// either, so window ids saved under another name belong to other windows.
enum LoginSession {
    private static let bootIDName = "kern.bootsessionuuid"
    // In the window server's session dictionary; a new one for every login.
    private static let loginIDKey = "CGSSessionUniqueSessionUUID"

    // Nil when either part is unknown: a partial name would match another login's.
    static var id: String? {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        guard let login = session?[loginIDKey] as? String, !login.isEmpty, !bootID.isEmpty
        else { return nil }
        return bootID + "/" + login
    }

    private static var bootID: String {
        var size = 0
        guard sysctlbyname(bootIDName, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(bootIDName, &buffer, &size, nil, 0) == 0 else { return "" }
        return String(cString: buffer)
    }
}
