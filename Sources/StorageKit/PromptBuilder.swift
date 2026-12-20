// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Text for "Copy prompt for Claude". Only `~`-relative paths, never the home path or
/// user name. Nothing is sent anywhere; the UI copies it on click.
public enum PromptBuilder {
    public static let question = """
        Which of these can I safely delete? For each one, tell me the right way to clear it \
        (app, command or setting), what I lose, and whether it comes back on its own.
        """

    public static func build(disk: DiskCapacity?, result: ScanResult) -> String {
        var out: [String] = []
        if let d = disk {
            out.append("My Mac's disk is \(Int((d.usedFraction * 100).rounded()))% full: "
                + "\(Bytes.format(d.used)) used of \(Bytes.format(d.total)), "
                + "\(Bytes.format(d.available)) available (\(Bytes.format(d.purgeable)) purgeable).")
        }
        out.append("An offline scan of my home folder (~) measured \(Bytes.format(result.totalBytes)).")

        func section(_ title: String, _ items: [Finding], total: Int64?) {
            guard !items.isEmpty else { return }
            out.append("")
            out.append(total.map { "\(title), about \(Bytes.format($0)):" } ?? "\(title):")
            for f in items {
                let indent = String(repeating: "  ", count: f.level)
                let note = f.explanation.isEmpty ? "" : " - \(clean(f.title)): \(f.explanation)"
                out.append("\(indent)- \(Bytes.format(f.bytes))  \(clean(f.displayPath))\(note)")
            }
        }
        section("Safe to clear (build output and caches that rebuild themselves)", result.safe, total: result.safeBytes)
        section("Big, but your call", result.yourCall, total: result.yourCallBytes)
        section("Biggest folders", result.biggest, total: nil)
        if result.unreadable > 0 {
            out.append("")
            out.append("\(result.unreadable) folders could not be read (no Full Disk Access).")
        }
        out.append("")
        out.append(question)
        return out.joined(separator: "\n")
    }

    /// File names are untrusted: keep them on one line.
    static func clean(_ s: String) -> String {
        String(s.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : Character($0) })
    }
}
