// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// A folder the scanner remembered. File names and sizes are untrusted data.
public struct ScanNode: Sendable, Equatable {
    /// Home-relative path, e.g. "Library/Caches/Foo".
    public var path: String
    public var bytes: Int64
    /// `.git` is a file (worktree) / a directory (repo).
    public var gitFile = false
    public var gitDir = false
    /// Which of `StorageRules.markerFiles` sit directly in this folder.
    public var markers: Set<String> = []

    public init(path: String, bytes: Int64, gitFile: Bool = false, gitDir: Bool = false, markers: Set<String> = []) {
        self.path = path
        self.bytes = bytes
        self.gitFile = gitFile
        self.gitDir = gitDir
        self.markers = markers
    }

    public var depth: Int { path.split(separator: "/").count }
    public var name: String { (path as NSString).lastPathComponent }
    public var parent: String { (path as NSString).deletingLastPathComponent }
}

public struct ScanTree: Sendable {
    public var home: URL
    /// Keyed by home-relative path.
    public var nodes: [String: ScanNode]
    public var totalBytes: Int64
    /// Folders that could not be listed (permissions).
    public var unreadable: Int

    public init(home: URL, nodes: [String: ScanNode], totalBytes: Int64, unreadable: Int) {
        self.home = home
        self.nodes = nodes
        self.totalBytes = totalBytes
        self.unreadable = unreadable
    }
}

public struct ScanProgress: Sendable, Equatable {
    /// `~`-relative display path of the folder being read.
    public var currentFolder: String
    public var bytesSoFar: Int64
    public var foldersScanned: Int
}

public enum ScanError: Error, Equatable {
    case notADirectory
}

/// Walks a home folder once, summing allocated sizes bottom-up. User-started and
/// cancellable (cancel the calling Task). Never follows symlinks, stays on the
/// home volume, skips iCloud / File Provider folders.
// ponytail: hardlinks counted twice; dedupe by inode if totals look wrong.
public actor Scanner {
    public static let skipped: Set<String> = ["Library/Mobile Documents", "Library/CloudStorage", ".Trash"]
    /// Hard recursion cap: the walk recurses per folder level on a small cooperative-pool
    /// stack. Deeper folders are skipped and counted in `unreadable`.
    public static let maxDepth = 64

    /// Folders up to this home-relative depth are remembered (drill-down limit).
    /// Deeper folders still count toward their parents' sizes.
    public let recordDepth: Int

    public init(recordDepth: Int = 4) {
        self.recordDepth = recordDepth
    }

    public func scan(home: URL, progress: @escaping @Sendable (ScanProgress) -> Void = { _ in }) throws -> ScanTree {
        let homePath = home.standardizedFileURL.path
        var st = stat()
        guard lstat(homePath, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { throw ScanError.notADirectory }
        var walker = Walker(recordDepth: recordDepth, device: st.st_dev, progress: progress)
        let root = try walker.walk(URL(fileURLWithPath: homePath, isDirectory: true), rel: "", insideMatch: false)
        return ScanTree(home: URL(fileURLWithPath: homePath, isDirectory: true), nodes: walker.nodes,
                        totalBytes: root.bytes, unreadable: walker.unreadable)
    }
}

private struct Walker {
    let recordDepth: Int
    let device: dev_t
    let progress: (ScanProgress) -> Void
    var nodes: [String: ScanNode] = [:]
    var unreadable = 0
    var bytesSoFar: Int64 = 0
    var folders = 0

    static let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey, .totalFileAllocatedSizeKey]

    init(recordDepth: Int, device: dev_t, progress: @escaping (ScanProgress) -> Void) {
        self.recordDepth = recordDepth
        self.device = device
        self.progress = progress
    }

    /// Returns the folder's size and whether it (or a descendant) was remembered.
    mutating func walk(_ dir: URL, rel: String, insideMatch: Bool) throws -> (bytes: Int64, recorded: Bool) {
        try Task.checkCancellation()
        // ponytail: recursive walk capped at maxDepth; switch to an explicit stack if real trees go deeper.
        if !rel.isEmpty, rel.split(separator: "/").count > Scanner.maxDepth {
            unreadable += 1
            return (0, false)
        }
        folders += 1
        if folders % 200 == 1 {
            progress(ScanProgress(currentFolder: rel.isEmpty ? "~" : "~/" + rel, bytesSoFar: bytesSoFar, foldersScanned: folders))
        }

        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: Walker.keys, options: [])
        } catch {
            if rel.isEmpty { throw error }
            unreadable += 1
            return (0, false)
        }

        var node = ScanNode(path: rel, bytes: 0)
        var subdirs: [(URL, String)] = []
        for url in entries {
            let name = url.lastPathComponent
            guard let v = try? url.resourceValues(forKeys: Set(Walker.keys)) else { continue }
            if v.isSymbolicLink == true { continue }              // never followed, never counted
            if v.isDirectory == true {
                if name == ".git" { node.gitDir = true }
                subdirs.append((url, rel.isEmpty ? name : rel + "/" + name))
            } else {
                let size = Int64(v.totalFileAllocatedSize ?? 0)
                node.bytes += size
                bytesSoFar += size
                if name == ".git" { node.gitFile = true }
                if StorageRules.markerFiles.contains(name) { node.markers.insert(name) }
            }
        }

        let depth = node.depth
        let interesting = !insideMatch && depth >= 2
            && (StorageRules.patternNames.contains(node.name) || node.gitFile || node.gitDir)
        // Inside a match (node_modules, a worktree...) only sizes matter.
        let childInside = insideMatch || node.gitFile || StorageRules.patternNames.contains(node.name)

        var childRecorded = false
        for (url, childRel) in subdirs {
            if Scanner.skipped.contains(childRel) { continue }
            var st = stat()
            guard lstat(url.path, &st) == 0, st.st_dev == device else { continue }  // other volume
            let child = try walk(url, rel: childRel, insideMatch: childInside)
            node.bytes += child.bytes
            childRecorded = childRecorded || child.recorded
        }

        // Remember shallow folders, pattern matches, and the parent chain of deeper matches
        // (the classifier needs a match's parent for its marker files).
        let record = !rel.isEmpty && (depth <= recordDepth || interesting || childRecorded)
        if record { nodes[rel] = node }
        return (node.bytes, record)
    }
}
