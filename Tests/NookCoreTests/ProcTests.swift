// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import NookCore

final class ProcTests: XCTestCase {
    func testToolsAreFixedAbsolutePaths() {
        XCTAssertEqual(Proc.Tool.allCases.map(\.path),
                       ["/usr/bin/top", "/usr/bin/pmset", "/usr/bin/sudo", "/usr/bin/osascript"])
        for tool in Proc.Tool.allCases {
            XCTAssertTrue(FileManager.default.isExecutableFile(atPath: tool.path), tool.path)
        }
    }

    func testEnvironmentIsMinimal() {
        XCTAssertEqual(Proc.environment, ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"])
    }

    func testTopSmoke() {
        let result = Proc.run(.top, ["-l", "1", "-n", "0"], timeout: 20)
        XCTAssertEqual(result.status, 0)
        XCTAssertTrue(result.stdout.contains("Processes:"), result.stdout)
    }

    func testArgvIsPassedVerbatimNotThroughAShell() {
        // One argv element containing shell syntax: a shell would split it and run echo.
        let result = Proc.run(.top, ["-l", "1; echo NOOK_INJECTED", "-n", "0"], timeout: 20)
        XCTAssertNotEqual(result.status, 0)
        XCTAssertFalse(result.stdout.contains("NOOK_INJECTED"))
    }

    func testTimeoutKillsTheChild() {
        let start = Date()
        let result = Proc.run(.top, ["-l", "0", "-s", "1", "-n", "0"], timeout: 1)
        XCTAssertEqual(result.status, -1)
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }
}
