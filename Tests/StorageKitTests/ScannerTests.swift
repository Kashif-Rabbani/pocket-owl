// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import StorageKit

final class ScannerTests: XCTestCase {
    var tree: TempTree!

    override func setUpWithError() throws { tree = try TempTree() }
    override func tearDown() { tree.cleanup() }

    func testSizesRollUpToParents() async throws {
        try tree.file("Projects/app/a.bin", bytes: 10_000)
        try tree.file("Projects/app/b.bin", bytes: 20_000)
        try tree.file("Projects/notes.txt", bytes: 5_000)
        try tree.file("top.txt", bytes: 1_000)

        let result = try await Scanner().scan(home: tree.root)
        let app = try tree.allocated("Projects/app/a.bin") + tree.allocated("Projects/app/b.bin")
        let notes = try tree.allocated("Projects/notes.txt")

        XCTAssertEqual(result.nodes["Projects/app"]?.bytes, app)
        XCTAssertGreaterThanOrEqual(app, 30_000)
        XCTAssertEqual(result.nodes["Projects"]?.bytes, app + notes)
        XCTAssertEqual(result.totalBytes, app + notes + (try tree.allocated("top.txt")))
        XCTAssertEqual(result.unreadable, 0)
        XCTAssertNil(result.nodes[""], "home itself is not a node")
    }

    func testSymlinksAreNotFollowedOrCounted() async throws {
        let outside = try TempTree()
        defer { outside.cleanup() }
        try outside.file("big/huge.bin", bytes: 500_000)
        try tree.file("real/file.bin", bytes: 4_000)
        try FileManager.default.createSymbolicLink(at: tree.root.appendingPathComponent("real/link"),
                                                   withDestinationURL: outside.root.appendingPathComponent("big"))
        try FileManager.default.createSymbolicLink(at: tree.root.appendingPathComponent("toplink"),
                                                   withDestinationURL: outside.root)

        let result = try await Scanner().scan(home: tree.root)
        XCTAssertNil(result.nodes["toplink"])
        XCTAssertNil(result.nodes["real/link"])
        XCTAssertEqual(result.totalBytes, try tree.allocated("real/file.bin"))
        XCTAssertLessThan(result.totalBytes, 500_000)
    }

    func testVeryDeepTreeIsCappedNotCrashing() async throws {
        // 150 levels: past the cap, and deep enough to overflow the stack without it.
        let deep = Array(repeating: "d", count: 150).joined(separator: "/")
        try tree.file(deep + "/far.bin", bytes: 9_000)
        try tree.file("shallow.bin", bytes: 2_000)

        let result = try await Scanner().scan(home: tree.root)
        XCTAssertEqual(result.unreadable, 1, "the one folder past the cap is counted")
        XCTAssertEqual(result.totalBytes, try tree.allocated("shallow.bin"), "bytes below the cap are not counted")
        XCTAssertNotNil(result.nodes["d"])
    }

    func testDepthLimitStillCountsDeepFiles() async throws {
        try tree.file("a/b/c/d/e/f/deep.bin", bytes: 8_000)
        let result = try await Scanner(recordDepth: 4).scan(home: tree.root)
        let size = try tree.allocated("a/b/c/d/e/f/deep.bin")
        XCTAssertEqual(result.nodes["a/b/c/d"]?.bytes, size)
        XCTAssertNil(result.nodes["a/b/c/d/e"], "below the drill depth nothing is remembered")
        XCTAssertNil(result.nodes["a/b/c/d/e/f"])
        XCTAssertEqual(result.nodes["a"]?.bytes, size)
    }

    func testPatternFoldersAndMarkersFoundBelowDepthLimit() async throws {
        try tree.file("code/x/y/z/app/build.gradle", bytes: 100)
        try tree.file("code/x/y/z/app/build/out.bin", bytes: 6_000)
        try tree.file("code/x/y/z/web/node_modules/pkg/node_modules/inner/i.js", bytes: 3_000)
        try tree.file("code/x/y/z/wt/.git", bytes: 40)
        try tree.file("code/x/y/z/repo/.git/HEAD", bytes: 40)

        let result = try await Scanner(recordDepth: 2).scan(home: tree.root)
        XCTAssertEqual(result.nodes["code/x/y/z/app"]?.markers, ["build.gradle"])
        XCTAssertEqual(result.nodes["code/x/y/z/app/build"]?.bytes, try tree.allocated("code/x/y/z/app/build/out.bin"))
        XCTAssertNotNil(result.nodes["code/x/y/z/web/node_modules"])
        XCTAssertNil(result.nodes["code/x/y/z/web/node_modules/pkg/node_modules"], "no matches inside a match")
        XCTAssertEqual(result.nodes["code/x/y/z/wt"]?.gitFile, true)
        XCTAssertEqual(result.nodes["code/x/y/z/repo"]?.gitDir, true)
        XCTAssertEqual(result.nodes["code/x/y"]?.gitDir, false)
    }

    func testSkipsCloudFolders() async throws {
        try tree.file("Library/Mobile Documents/doc.bin", bytes: 50_000)
        try tree.file("Library/CloudStorage/Drive/f.bin", bytes: 50_000)
        try tree.file("Library/Caches/c.bin", bytes: 2_000)
        let result = try await Scanner().scan(home: tree.root)
        XCTAssertNil(result.nodes["Library/Mobile Documents"])
        XCTAssertNil(result.nodes["Library/CloudStorage"])
        XCTAssertEqual(result.nodes["Library"]?.bytes, try tree.allocated("Library/Caches/c.bin"))
    }

    func testUnreadableFoldersAreCountedNotFatal() async throws {
        let locked = try tree.dir("locked")
        try tree.file("locked/secret.bin", bytes: 1_000)
        try tree.file("open/f.bin", bytes: 1_000)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path) }

        let result = try await Scanner().scan(home: tree.root)
        XCTAssertEqual(result.unreadable, 1)
        XCTAssertEqual(result.nodes["open"]?.bytes, try tree.allocated("open/f.bin"))
    }

    func testMissingHomeThrows() async {
        do {
            _ = try await Scanner().scan(home: tree.root.appendingPathComponent("nope"))
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? ScanError, .notADirectory)
        }
    }

    func testCancelStopsTheScan() async throws {
        for i in 0..<600 { try tree.dir("d\(i % 30)/e\(i)") }
        let calls = Counter()
        do {
            // The progress callback runs on the scanning task; cancel it on the first report.
            _ = try await Scanner().scan(home: tree.root) { _ in
                calls.bump()
                withUnsafeCurrentTask { $0?.cancel() }
            }
            XCTFail("a cancelled scan must not return a result")
        } catch {
            XCTAssertTrue(error is CancellationError, "got \(error)")
        }
        XCTAssertEqual(calls.value, 1, "the walk stopped right after cancel")
    }

    func testAlreadyCancelledTaskThrows() async {
        let root: URL = tree.root
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await Scanner().scan(home: root)
        }
        do {
            _ = try await task.value
            XCTFail("expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testFiftyThousandFilesUnderTenSeconds() async throws {
        let fm = FileManager.default
        for d in 0..<100 {
            let dir = try tree.dir("bulk/d\(d / 10)/e\(d)")
            for f in 0..<500 { fm.createFile(atPath: dir.appendingPathComponent("f\(f)").path, contents: nil) }
        }
        let start = Date()
        let result = try await Scanner().scan(home: tree.root)
        let elapsed = Date().timeIntervalSince(start)
        print("scan of 50k files took \(elapsed) s")
        XCTAssertLessThan(elapsed, 10, "scan took \(elapsed) s")
        XCTAssertEqual(result.nodes["bulk/d9/e99"]?.bytes, 0)
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    var value: Int { lock.withLock { n } }
    func bump() { lock.withLock { n += 1 } }
}
