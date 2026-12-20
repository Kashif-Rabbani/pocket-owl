// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import MemoryKit

final class TopParserTests: XCTestCase {
    private let mib: UInt64 = 1 << 20

    func testArgumentsAreFixed() {
        XCTAssertEqual(TopParser.arguments, ["-l", "1", "-o", "mem", "-n", "8", "-stats", "pid,command,mem"])
    }

    func testParsesRealTopOutput() {
        let output = """
        Processes: 812 total, 4 running, 808 sleeping, 4120 threads
        2026/12/19 06:17:01
        Load Avg: 2.10, 2.31, 2.40
        PhysMem: 31G used (3604M wired, 6380M compressor), 551M unused.
        Networks: packets: 285165076/300G in, 159744424/140G out.

        PID    COMMAND          MEM
        608    WindowServer     2339M
        15506  java             1832M+
        41036  Claude Helper (R 820M-
        42957  Notes            615K
        80863* Google Chrome He 2G
        7      kernel_task      12B
        """
        let rows = TopParser.parse(output)
        XCTAssertEqual(rows, [
            ProcRow(pid: 608, name: "WindowServer", bytes: 2339 * mib),
            ProcRow(pid: 15506, name: "java", bytes: 1832 * mib),
            ProcRow(pid: 41036, name: "Claude Helper (R", bytes: 820 * mib),
            ProcRow(pid: 42957, name: "Notes", bytes: 615 * 1024),
            ProcRow(pid: 80863, name: "Google Chrome He", bytes: 2 << 30),
            ProcRow(pid: 7, name: "kernel_task", bytes: 12),
        ])
    }

    func testFractionalAndUnitlessValues() {
        XCTAssertEqual(TopParser.parseLine("12 a b 1.5G")?.bytes, UInt64(1.5 * Double(1 << 30)))
        XCTAssertEqual(TopParser.parseLine("12 a b 4096")?.bytes, 4096)
        XCTAssertEqual(TopParser.parseLine("12 two  spaces 3M+-")?.name, "two spaces")
    }

    func testRejectsGarbage() {
        let garbage = [
            "", "   ", "PID COMMAND MEM", "hello world 12M", "0 idle 12M", "-5 neg 12M", "12 noname",
            "12 name 12X", "12 name M", "12 name 1e9G", "12 name nan", "12 name 12M%", "99999999999 big 1M",
            "12 name ..M", "12 name 9999999999T",
        ]
        for line in garbage {
            XCTAssertNil(TopParser.parseLine(line), "should reject: \(line)")
        }
        XCTAssertEqual(TopParser.parse(garbage.joined(separator: "\n")), [])
    }

    func testNameIsDataNotFormat() {
        let row = TopParser.parseLine("42 %@%n%s evil; rm -rf ~ 1M")
        XCTAssertEqual(row?.name, "%@%n%s evil; rm -rf ~")
        XCTAssertEqual(row?.pid, 42)
    }
}
