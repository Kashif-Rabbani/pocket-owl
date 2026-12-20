// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public struct Finding: Sendable, Hashable, Identifiable {
    /// Home-relative path; unique within a ScanResult group.
    public let path: String
    public let title: String
    /// Size shown for this row (for an ancestor of other findings: without them).
    public let bytes: Int64
    /// Full on-disk size of the folder: what Move to Trash actually moves (includes nested findings).
    public let trashBytes: Int64
    public let explanation: String
    /// Indentation level (biggest-folders drill-down only).
    public let level: Int

    public var id: String { path }
    public var displayPath: String { "~/" + path }

    public init(path: String, title: String, bytes: Int64, explanation: String, level: Int = 0,
                trashBytes: Int64? = nil) {
        self.path = path
        self.title = title
        self.bytes = bytes
        self.trashBytes = trashBytes ?? bytes
        self.explanation = explanation
        self.level = level
    }
}

public struct ScanResult: Sendable {
    public var home: URL
    public var safe: [Finding]
    public var yourCall: [Finding]
    public var biggest: [Finding]
    public var unreadable: Int
    public var totalBytes: Int64

    public var safeBytes: Int64 { safe.reduce(0) { $0 + $1.bytes } }
    public var yourCallBytes: Int64 { yourCall.reduce(0) { $0 + $1.bytes } }

    /// Every home-relative path the user may act on (TrashGuard rule a).
    public var allPaths: Set<String> { Set((safe + yourCall + biggest).map(\.path)) }

    public func url(for path: String) -> URL { home.appendingPathComponent(path) }

    /// Drops findings at or under the given paths (after they went to the Trash).
    public func removing(_ paths: Set<String>) -> ScanResult {
        func gone(_ f: Finding) -> Bool { paths.contains { f.path == $0 || f.path.hasPrefix($0 + "/") } }
        var r = self
        r.safe.removeAll(where: gone)
        r.yourCall.removeAll(where: gone)
        r.biggest.removeAll(where: gone)
        return r
    }
}

public enum Bytes {
    /// Finder-style decimal units ("9.8 GB").
    public static func format(_ n: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }
}

/// Scan tree + rules -> grouped findings. Pure.
public enum Classifier {
    public static func classify(_ tree: ScanTree, rules: [StorageRule] = StorageRules.all,
                                drillBytes: Int64 = 1_000_000_000, maxDepth: Int = 4) -> ScanResult {
        let nodes = tree.nodes.values.sorted { $0.bytes != $1.bytes ? $0.bytes > $1.bytes : $0.path < $1.path }
        var children: [String: [ScanNode]] = [:]
        for n in nodes { children[n.parent, default: []].append(n) }   // keeps size order

        // Candidates in priority order: exact paths, per-child folders, name patterns, projects.
        var candidates: [(StorageRule, ScanNode, String)] = []
        func pass(_ keep: (StorageRule.Match) -> Bool) {
            for rule in rules where keep(rule.match) {
                switch rule.match {
                case .path(let p):
                    if let n = tree.nodes[p] { candidates.append((rule, n, rule.title)) }
                case .childrenOf(let dir):
                    for n in children[dir] ?? [] { candidates.append((rule, n, "\(rule.title): \(n.name)")) }
                case .named(let name, let beside):
                    for n in nodes where n.depth >= 2 && n.name == name {
                        if !beside.isEmpty {
                            guard let parent = tree.nodes[n.parent], !parent.markers.isDisjoint(with: beside) else { continue }
                        }
                        candidates.append((rule, n, "\(rule.title) in ~/\(n.parent)"))
                    }
                case .gitWorktree:
                    for n in nodes where n.depth >= 2 && n.gitFile { candidates.append((rule, n, "\(rule.title): ~/\(n.path)")) }
                case .gitRepo:
                    for n in nodes where n.depth >= 1 && n.gitDir { candidates.append((rule, n, "\(rule.title): ~/\(n.path)")) }
                }
            }
        }
        pass { if case .path = $0 { return true }; return false }
        pass { if case .childrenOf = $0 { return true }; return false }
        pass { switch $0 { case .named, .gitWorktree: return true; default: return false } }
        pass { if case .gitRepo = $0 { return true }; return false }

        // Accept each path once; skip anything under an accepted path; an ancestor of
        // accepted paths shows its size without them so group totals do not double count.
        // ponytail: O(candidates x accepted) scans; fine for typical homes, use a path trie if
        // homes with thousands of repos/node_modules get slow.
        var accepted: [(path: String, net: Int64)] = []
        var safe: [Finding] = []
        var yourCall: [Finding] = []
        for (rule, node, title) in candidates {
            if accepted.contains(where: { node.path == $0.path || node.path.hasPrefix($0.path + "/") }) { continue }
            let inside = accepted.filter { $0.path.hasPrefix(node.path + "/") }.reduce(Int64(0)) { $0 + $1.net }
            let net = node.bytes - inside
            guard net > 0, net >= rule.minBytes else { continue }
            accepted.append((node.path, net))
            let f = Finding(path: node.path, title: title, bytes: net, explanation: rule.explanation,
                            trashBytes: node.bytes)
            if rule.category == .safe { safe.append(f) } else { yourCall.append(f) }
        }
        safe.sort { $0.bytes > $1.bytes }
        yourCall.sort { $0.bytes > $1.bytes }

        // Biggest folders: top level of ~ and ~/Library, drilling into anything over drillBytes.
        var biggest: [Finding] = []
        func drill(_ n: ScanNode, level: Int) {
            biggest.append(Finding(path: n.path, title: n.name, bytes: n.bytes, explanation: "", level: level))
            guard n.bytes >= drillBytes, n.depth < maxDepth else { return }
            for c in (children[n.path] ?? []).prefix(10) { drill(c, level: level + 1) }
        }
        let roots = nodes.filter { ($0.depth == 1 && $0.path != "Library") || ($0.depth == 2 && $0.parent == "Library") }
        for n in roots.prefix(12) { drill(n, level: 0) }

        return ScanResult(home: tree.home, safe: safe, yourCall: yourCall, biggest: biggest,
                          unreadable: tree.unreadable, totalBytes: tree.totalBytes)
    }
}
