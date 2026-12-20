// SPDX-License-Identifier: GPL-3.0-or-later
// Derived from Stats (MIT, (c) Serhiy Mytrovtsiy): top argv and row shape.
import Foundation

public struct ProcRow: Sendable, Equatable {
    public var pid: Int32
    public var name: String
    public var bytes: UInt64
}

/// Parses `top -l 1 -o mem -n 8 -stats pid,command,mem`. Output is untrusted data: it is
/// never passed to a process, a format string, or a log.
public enum TopParser {
    public static let arguments = ["-l", "1", "-o", "mem", "-n", "8", "-stats", "pid,command,mem"]

    public static func parse(_ output: String) -> [ProcRow] {
        output.split(whereSeparator: \.isNewline).compactMap { parseLine(String($0)) }
    }

    /// A row is `<pid>[*] <command, may contain spaces> <number>[K|M|G|T|B][+|-]`.
    static func parseLine(_ line: String) -> ProcRow? {
        let fields = line.split(separator: " ", omittingEmptySubsequences: true)
        guard fields.count >= 3 else { return nil }
        var pidField = Substring(fields[0])
        while pidField.last == "*" { pidField = pidField.dropLast() }
        guard let pid = Int32(pidField), pid > 0, let bytes = parseBytes(String(fields[fields.count - 1])) else {
            return nil
        }
        let name = fields[1..<(fields.count - 1)].joined(separator: " ")
        guard !name.isEmpty else { return nil }
        return ProcRow(pid: pid, name: name, bytes: bytes)
    }

    static func parseBytes(_ raw: String) -> UInt64? {
        var s = Substring(raw)
        while let c = s.last, c == "+" || c == "-" { s = s.dropLast() }
        var multiplier: Double = 1
        if let unit = s.last, unit.isLetter {
            switch unit {
            case "B": multiplier = 1
            case "K": multiplier = 1024
            case "M": multiplier = 1024 * 1024
            case "G": multiplier = 1024 * 1024 * 1024
            case "T": multiplier = 1024 * 1024 * 1024 * 1024
            default: return nil
            }
            s = s.dropLast()
        }
        guard !s.isEmpty, s.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              let value = Double(s), value.isFinite else { return nil }
        let bytes = value * multiplier
        guard bytes < 1e18 else { return nil }
        return UInt64(bytes)
    }
}
