// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import OwlCore

final class PrivateFilesTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("pocketowl-pf-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testAppSupportDirIs0700() throws {
        let dir = try PrivateFiles.appSupportDir(base: root)
        XCTAssertEqual(dir.lastPathComponent, "PocketOwl")
        XCTAssertEqual(try PrivateFiles.mode(of: dir), 0o700)
    }

    func testLegacyFolderMovesOnceAndNeverOverwrites() throws {
        let fm = FileManager.default
        let old = root.appendingPathComponent("Nook/Clipboard", isDirectory: true)
        try fm.createDirectory(at: old, withIntermediateDirectories: true)
        PrivateFiles.migrateLegacyFolder(named: "Nook", base: root)
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("PocketOwl/Clipboard").path))
        XCTAssertFalse(fm.fileExists(atPath: root.appendingPathComponent("Nook").path))

        // A second old folder must not replace data that already lives under the new name.
        try fm.createDirectory(at: root.appendingPathComponent("Nook/Other"), withIntermediateDirectories: true)
        PrivateFiles.migrateLegacyFolder(named: "Nook", base: root)
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("PocketOwl/Clipboard").path))
        XCTAssertTrue(fm.fileExists(atPath: root.appendingPathComponent("Nook/Other").path))
    }

    func testLegacyFolderSymlinkIsNotMoved() throws {
        let fm = FileManager.default
        try fm.createSymbolicLink(at: root.appendingPathComponent("Nook"), withDestinationURL: fm.temporaryDirectory)
        PrivateFiles.migrateLegacyFolder(named: "Nook", base: root)
        XCTAssertFalse(fm.fileExists(atPath: root.appendingPathComponent("PocketOwl").path))
    }

    func testEnsurePrivateTightensExistingDir() throws {
        let dir = root.appendingPathComponent("loose")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o755])
        XCTAssertEqual(try PrivateFiles.mode(of: dir), 0o755)
        try PrivateFiles.ensurePrivate(dir)
        XCTAssertEqual(try PrivateFiles.mode(of: dir), 0o700)
    }

    func testRefusesSymlinkedDir() throws {
        let target = root.appendingPathComponent("elsewhere")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        let link = root.appendingPathComponent("PocketOwl")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        XCTAssertThrowsError(try PrivateFiles.appSupportDir(base: root)) {
            XCTAssertEqual($0 as? PrivateFilesError, .symlink("PocketOwl"))
        }
    }

    func testRefusesRegularFile() throws {
        let file = root.appendingPathComponent("PocketOwl")
        try Data().write(to: file)
        XCTAssertThrowsError(try PrivateFiles.appSupportDir(base: root)) {
            XCTAssertEqual($0 as? PrivateFilesError, .notDirectory("PocketOwl"))
        }
    }
}
