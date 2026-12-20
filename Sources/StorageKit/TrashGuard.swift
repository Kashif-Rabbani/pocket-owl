// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import NookCore

/// Validation before anything goes to the Trash. Nothing in StorageKit deletes files;
/// the only removal path is `FileManager.trashItem` after `TrashGuard` and a confirmation.
public enum TrashGuard {
    public enum Rejection: Error, Equatable, Sendable {
        case outsideHome
        case protected
        case notInScan
        case missing
        case symlink
    }

    /// Home-relative paths that are never trashed ("" is home itself).
    public static let protectedPaths: Set<String> = [
        "", "Library", "Documents", "Desktop", "Downloads", "Pictures", "Music", "Movies",
        "Library/Application Support", "Library/Preferences", "Library/Keychains", "Library/Mail",
        "Library/Messages", "Library/Containers", "Library/Group Containers", "Library/Mobile Documents",
        ".Trash",
    ]

    /// Folders whose contents are also protected (personal data or the Trash itself).
    public static let protectedTrees: [String] = [
        ".Trash", "Library/Keychains", "Library/Mail", "Library/Messages", "Library/Preferences",
        "Library/Mobile Documents", "Library/Group Containers",
    ]

    /// True when a home-relative path is protected itself or lies inside a protected tree.
    public static func isProtected(_ rel: String) -> Bool {
        protectedPaths.contains(rel) || protectedTrees.contains { rel.hasPrefix($0 + "/") }
    }

    /// Returns nil when `url` may be trashed. `allowed` = home-relative paths of the current scan.
    public static func check(_ url: URL, home: URL, allowed: Set<String>) -> Rejection? {
        let homePath = home.standardizedFileURL.path
        let path = url.standardizedFileURL.path            // folds `.` and `..`
        guard path == homePath || path.hasPrefix(homePath + "/") else { return .outsideHome }
        let rel = path == homePath ? "" : String(path.dropFirst(homePath.count + 1))
        if isProtected(rel) { return .protected }
        guard allowed.contains(rel) else { return .notInScan }

        var st = stat()
        guard lstat(path, &st) == 0 else { return .missing }
        if (st.st_mode & S_IFMT) == S_IFLNK { return .symlink }

        // Resolved path must be exactly resolved home + rel: catches symlinked parent folders.
        guard let realHome = realPath(homePath), let real = realPath(path), real == realHome + "/" + rel else {
            return .outsideHome
        }
        return nil
    }

    static func realPath(_ p: String) -> String? {
        guard let r = realpath(p, nil) else { return nil }
        defer { free(r) }
        return String(cString: r)
    }
}

/// Confirm + trash for findings the user selected. Trash and confirm are injectable for tests.
@MainActor
public struct Trasher {
    public struct Outcome: Equatable {
        public var trashed: [String] = []
        public var rejected: [String: TrashGuard.Rejection] = [:]
        public var failed: [String] = []
        public var cancelled = false
    }

    var confirm: (_ title: String, _ detail: String) -> Bool = {
        Confirm.destructive(title: $0, detail: $1, button: "Move to Trash")
    }
    var trash: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    public init() {}

    public func run(_ items: [Finding], in result: ScanResult) -> Outcome {
        var out = Outcome()
        let allowed = result.allPaths
        var valid: [Finding] = []
        for f in items {
            if let why = TrashGuard.check(result.url(for: f.path), home: result.home, allowed: allowed) {
                out.rejected[f.path] = why
            } else if !valid.contains(where: { $0.path == f.path }) {
                valid.append(f)
            }
        }
        // An item inside another selected item moves with it: drop it so nothing is counted twice.
        let roots = valid
        valid.removeAll { f in roots.contains { f.path.hasPrefix($0.path + "/") } }
        guard !valid.isEmpty else { return out }

        // Full folder sizes: a project's row shows its net size, but trashing moves everything in it.
        let total = valid.reduce(Int64(0)) { $0 + $1.trashBytes }
        var lines = valid.prefix(12).map { "\(PromptBuilder.clean($0.displayPath))  (\(Bytes.format($0.trashBytes)))" }
        if valid.count > 12 { lines.append("and \(valid.count - 12) more") }
        if !out.rejected.isEmpty { lines.append("\n\(out.rejected.count) protected or changed item(s) will be skipped.") }
        let title = "Move \(valid.count) item\(valid.count == 1 ? "" : "s") (\(Bytes.format(total))) to the Trash?"
        guard confirm(title, lines.joined(separator: "\n") + "\n\nYou can restore them from the Trash until you empty it.") else {
            out.cancelled = true
            return out
        }
        for f in valid {
            let url = result.url(for: f.path)
            // Re-check: the disk may have changed while the dialog was open.
            if let why = TrashGuard.check(url, home: result.home, allowed: allowed) {
                out.rejected[f.path] = why
                continue
            }
            do {
                try trash(url)
                out.trashed.append(f.path)
            } catch {
                Log.make("storage").error("Trash failed: \(error.localizedDescription, privacy: .private)")
                out.failed.append(f.path)
            }
        }
        return out
    }
}
