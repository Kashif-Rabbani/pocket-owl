// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum PrivateFilesError: Error, Equatable {
    case symlink(String)
    case notDirectory(String)
}

/// Owner-only directories and files for Pocket Owl's data.
public enum PrivateFiles {
    public static let appFolderName = "PocketOwl"

    /// `~/Library/Application Support/PocketOwl`, created with mode 0700.
    /// `base` overrides the Application Support folder (tests).
    public static func appSupportDir(base: URL? = nil) throws -> URL {
        let root = try base ?? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return try ensurePrivate(root.appendingPathComponent(appFolderName, isDirectory: true))
    }

    /// One-time move of the former app folder (the app was renamed) to `appFolderName`, only
    /// when the old one is a real directory and the new one does not exist yet.
    // ponytail: rename migration; delete once no install predates the rename.
    public static func migrateLegacyFolder(named old: String, base: URL? = nil) {
        let fm = FileManager.default
        guard let root = try? base ?? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                             appropriateFor: nil, create: false) else { return }
        let from = root.appendingPathComponent(old, isDirectory: true)
        let to = root.appendingPathComponent(appFolderName, isDirectory: true)
        guard (try? fm.attributesOfItem(atPath: from.path)[.type]) as? FileAttributeType == .typeDirectory,
              !fm.fileExists(atPath: to.path) else { return }
        try? fm.moveItem(at: from, to: to)
    }

    /// Creates `url` as a 0700 directory, or tightens an existing one to 0700.
    /// Refuses a symlink or a non-directory at that path.
    @discardableResult
    public static func ensurePrivate(_ url: URL) throws -> URL {
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: url.path) {
            let type = attrs[.type] as? FileAttributeType
            if type == .typeSymbolicLink { throw PrivateFilesError.symlink(url.lastPathComponent) }
            guard type == .typeDirectory else { throw PrivateFilesError.notDirectory(url.lastPathComponent) }
        } else {
            try fm.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try setMode(0o700, url)
        return url
    }

    public static func setMode(_ mode: Int, _ url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }

    public static func mode(of url: URL) throws -> Int {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs[.posixPermissions] as? NSNumber)?.intValue ?? -1
    }
}
