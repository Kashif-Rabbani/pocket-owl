// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import StorageKit

final class ClassifierTests: XCTestCase {
    let gb: Int64 = 1_000_000_000
    let mb: Int64 = 1_000_000

    private func tree(_ nodes: [ScanNode], unreadable: Int = 0) -> ScanTree {
        ScanTree(home: URL(fileURLWithPath: "/fake/home"),
                 nodes: Dictionary(uniqueKeysWithValues: nodes.map { ($0.path, $0) }),
                 totalBytes: 500 * gb, unreadable: unreadable)
    }

    private func paths(_ f: [Finding]) -> [String] { f.map(\.path) }

    func testFixturesLandInTheRightGroup() {
        let r = Classifier.classify(tree([
            ScanNode(path: "Library", bytes: 120 * gb),
            ScanNode(path: "Library/Developer", bytes: 40 * gb),
            ScanNode(path: "Library/Developer/Xcode", bytes: 25 * gb),
            ScanNode(path: "Library/Developer/Xcode/DerivedData", bytes: 9 * gb),
            ScanNode(path: "Library/Developer/Xcode/iOS DeviceSupport", bytes: 4 * gb),
            ScanNode(path: "Library/Developer/Xcode/Archives", bytes: 7 * gb),
            ScanNode(path: "Library/Caches", bytes: 6 * gb),
            ScanNode(path: "Library/Caches/Homebrew", bytes: 2 * gb),
            ScanNode(path: "Library/Caches/com.google.Chrome", bytes: 3 * gb),
            ScanNode(path: "Library/Caches/tiny.app", bytes: 1 * mb),
            ScanNode(path: "Library/Application Support", bytes: 30 * gb),
            ScanNode(path: "Library/Application Support/Claude", bytes: 12 * gb),
            ScanNode(path: "Library/Application Support/Small", bytes: 200 * mb),
            ScanNode(path: ".android", bytes: 24 * gb),
            ScanNode(path: ".android/avd", bytes: 24 * gb),
            ScanNode(path: ".claude", bytes: 16 * gb),
            ScanNode(path: ".claude/projects", bytes: 15 * gb),
            ScanNode(path: "git", bytes: 60 * gb),
            ScanNode(path: "git/web", bytes: 1_500 * mb, gitDir: true),   // 0.5 GB without node_modules
            ScanNode(path: "git/web/node_modules", bytes: 1 * gb),
            ScanNode(path: "git/android", bytes: 20 * gb, gitDir: true, markers: ["build.gradle"]),
            ScanNode(path: "git/android/build", bytes: 7 * gb),
            ScanNode(path: "git/android-wt", bytes: 11 * gb, gitFile: true),
            ScanNode(path: "git/cpp", bytes: 3 * gb),
            ScanNode(path: "git/cpp/build", bytes: 2 * gb),   // no build.gradle beside it
        ]))

        XCTAssertEqual(Set(paths(r.safe)), [
            "Library/Developer/Xcode/DerivedData", "Library/Developer/Xcode/iOS DeviceSupport",
            "Library/Caches/Homebrew", "Library/Caches/com.google.Chrome",
            "git/android/build",
        ])
        XCTAssertEqual(Set(paths(r.yourCall)), [
            "Library/Developer/Xcode/Archives", "Library/Application Support/Claude",
            ".android/avd", ".claude/projects", "git/web/node_modules", "git/android", "git/android-wt",
        ])
        XCTAssertEqual(r.safe.first?.path, "Library/Developer/Xcode/DerivedData", "sorted by size")
        XCTAssertTrue(r.yourCall.first { $0.path == "git/android-wt" }?.explanation.contains("uncommitted") ?? false)
        let chrome = r.safe.first { $0.path == "Library/Caches/com.google.Chrome" }
        XCTAssertEqual(chrome?.title, "App cache: com.google.Chrome")
        XCTAssertFalse(chrome?.explanation.isEmpty ?? true)
    }

    func testProjectShowsSizeWithoutItemsListedInside() {
        let r = Classifier.classify(tree([
            ScanNode(path: "git", bytes: 30 * gb),
            ScanNode(path: "git/app", bytes: 20 * gb, gitDir: true, markers: ["build.gradle"]),
            ScanNode(path: "git/app/build", bytes: 7 * gb),
            ScanNode(path: "git/app/node_modules", bytes: 3 * gb),
            ScanNode(path: "git/small", bytes: 3 * gb, gitDir: true),
            ScanNode(path: "git/small/node_modules", bytes: Int64(2.5 * Double(gb))),
        ]))
        XCTAssertEqual(r.yourCall.first { $0.path == "git/app" }?.bytes, 10 * gb)
        XCTAssertEqual(r.yourCall.first { $0.path == "git/app" }?.trashBytes, 20 * gb, "trash moves the whole folder")
        XCTAssertEqual(r.safe.first { $0.path == "git/app/build" }?.trashBytes, 7 * gb)
        XCTAssertNil(r.yourCall.first { $0.path == "git/small" }, "0.5 GB left is under the 1 GB project floor")
        XCTAssertEqual(r.safeBytes + r.yourCallBytes, 7 * gb + 3 * gb + 10 * gb + Int64(2.5 * Double(gb)))
    }

    func testNoFindingInsideAnother() {
        let r = Classifier.classify(tree([
            ScanNode(path: "Library/Developer/Xcode/DerivedData", bytes: 5 * gb),
            ScanNode(path: "Library/Developer/Xcode/DerivedData/App-abc/Build", bytes: 4 * gb),
            ScanNode(path: "Library/Developer/Xcode/DerivedData/App-abc/node_modules", bytes: 1 * gb),
        ]))
        XCTAssertEqual(paths(r.safe), ["Library/Developer/Xcode/DerivedData"])
        XCTAssertTrue(r.yourCall.isEmpty)
    }

    func testSpecificRuleBeatsChildrenRule() {
        let r = Classifier.classify(tree([
            ScanNode(path: "Library/Containers/com.docker.docker", bytes: 40 * gb),
            ScanNode(path: "Library/Containers/com.other.app", bytes: 2 * gb),
        ]))
        XCTAssertEqual(r.yourCall.first { $0.path == "Library/Containers/com.docker.docker" }?.title, "Docker Desktop data")
        XCTAssertEqual(r.yourCall.filter { $0.path == "Library/Containers/com.docker.docker" }.count, 1)
        XCTAssertNotNil(r.yourCall.first { $0.path == "Library/Containers/com.other.app" })
    }

    func testNamePatternsIgnoreHomeTopLevel() {
        let r = Classifier.classify(tree([
            ScanNode(path: ".gradle", bytes: 13 * gb),
            ScanNode(path: ".gradle/caches", bytes: 10 * gb),
            ScanNode(path: "build", bytes: 2 * gb),
        ]))
        XCTAssertEqual(paths(r.safe), [".gradle/caches"])
    }

    func testBiggestDrillsIntoLargeFolders() {
        var nodes = [
            ScanNode(path: "Library", bytes: 50 * gb),
            ScanNode(path: "Library/Application Support", bytes: 30 * gb),
            ScanNode(path: "Library/Application Support/Claude", bytes: 12 * gb),
            ScanNode(path: "Library/Application Support/Claude/vm_bundles", bytes: 11 * gb),
            ScanNode(path: "Downloads", bytes: 500 * mb),
            ScanNode(path: "Downloads/a.dmg", bytes: 400 * mb),
        ]
        for i in 0..<15 { nodes.append(ScanNode(path: "projects/p\(i)", bytes: Int64(100 + i) * mb)) }
        nodes.append(ScanNode(path: "projects", bytes: 5 * gb))
        let r = Classifier.classify(tree(nodes), rules: [])

        XCTAssertEqual(r.biggest.first?.path, "Library/Application Support")
        XCTAssertFalse(r.biggest.contains { $0.path == "Library" }, "Library is shown by its children")
        let claude = r.biggest.first { $0.path == "Library/Application Support/Claude" }
        XCTAssertEqual(claude?.level, 1)
        XCTAssertEqual(r.biggest.first { $0.path == "Library/Application Support/Claude/vm_bundles" }?.level, 2)
        XCTAssertEqual(r.biggest.filter { $0.path.hasPrefix("projects/") }.count, 10, "top 10 children only")
        XCTAssertEqual(r.biggest.first { $0.path.hasPrefix("projects/") }?.path, "projects/p14")
        XCTAssertNil(r.biggest.first { $0.path == "Downloads/a.dmg" }, "no drill below the 1 GB threshold")
    }

    func testUnreadableAndRemoving() {
        let r = Classifier.classify(tree([
            ScanNode(path: "Library/Caches/Homebrew", bytes: 2 * gb),
            ScanNode(path: "Library/Caches/Homebrew/downloads", bytes: 2 * gb),
        ], unreadable: 3))
        XCTAssertEqual(r.unreadable, 3)
        XCTAssertEqual(r.removing(["Library/Caches/Homebrew"]).safe, [])
        XCTAssertEqual(r.removing(["Library/Caches/Home"]).safe.count, 1, "prefix match is per path component")
    }

    func testEndToEndOnTempTree() async throws {
        let t = try TempTree()
        defer { t.cleanup() }
        try t.file("Library/Developer/Xcode/DerivedData/App/x.o", bytes: 30_000)
        try t.file("Library/Caches/com.example.app/blob", bytes: 30_000)
        try t.file("src/site/node_modules/left-pad/index.js", bytes: 30_000)
        try t.file("src/site/package.json", bytes: 100)
        try t.file("Documents/report.pdf", bytes: 30_000)

        let scanned = try await Scanner().scan(home: t.root)
        let rules = StorageRules.all.map { r -> StorageRule in var r = r; r.minBytes = 1; return r }
        let r = Classifier.classify(scanned, rules: rules)
        XCTAssertEqual(Set(paths(r.safe)), ["Library/Developer/Xcode/DerivedData", "Library/Caches/com.example.app"])
        XCTAssertEqual(paths(r.yourCall), ["src/site/node_modules"])
        XCTAssertEqual(r.home.path, t.root.standardizedFileURL.path)
    }
}
