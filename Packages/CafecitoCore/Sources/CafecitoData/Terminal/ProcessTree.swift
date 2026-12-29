import Darwin
import Foundation

public enum ProcessTree {
    private static let maximumDepth = 6

    public static func hasDescendant(named name: String, below processID: pid_t) -> Bool {
        guard processID > 0 else { return false }
        return search(name, below: processID, depth: 0)
    }

    public static func hasChild(below processID: pid_t) -> Bool {
        processID > 0 && !children(of: processID).isEmpty
    }

    private static func search(_ name: String, below processID: pid_t, depth: Int) -> Bool {
        guard depth < maximumDepth else { return false }
        for child in children(of: processID) {
            if Self.name(of: child) == name || search(name, below: child, depth: depth + 1) {
                return true
            }
        }
        return false
    }

    private static func children(of processID: pid_t) -> [pid_t] {
        let capacity = 256
        var buffer = [pid_t](repeating: 0, count: capacity)
        let found = proc_listchildpids(processID, &buffer, Int32(capacity * MemoryLayout<pid_t>.size))
        guard found > 0 else { return [] }
        return buffer.filter { $0 > 0 }
    }

    private static func name(of processID: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 256)
        guard proc_name(processID, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
