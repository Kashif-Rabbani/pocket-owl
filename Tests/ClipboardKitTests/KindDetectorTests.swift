// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import ClipboardKit

final class KindDetectorTests: XCTestCase {
    func testKindTable() {
        let table: [(String, ClipKind)] = [
            ("https://example.com/path?q=1", .link),
            ("http://example.com", .link),
            ("  https://example.com  \n", .link),
            ("mailto:someone@example.com", .link),
            ("HTTPS://EXAMPLE.COM", .link),
            ("https://example.com and more", .text),
            ("see https://example.com", .text),
            ("https://", .text),
            ("mailto:", .text),
            ("ftp://example.com", .text),
            ("javascript:alert(1)", .text),
            ("file:///etc/passwd", .text),
            ("example.com", .text),
            ("#fff", .color),
            ("#FF8800", .color),
            ("#ff880080", .color),
            ("#ff88", .text),
            ("#ggg", .text),
            ("rgb(255, 0, 0)", .color),
            ("rgba(255,0,0,0.5)", .color),
            ("rgb(255 0 0 / 50%)", .color),
            ("rgb(300, 0, 0)", .text),
            ("rgb(1,2)", .text),
            ("hsl(120, 100%, 50%)", .color),
            ("hsla(120deg, 100%, 50%, 0.3)", .color),
            ("hsl(120, 100, 50)", .text),
            ("hello world", .text),
            ("", .text),
        ]
        for (input, expected) in table {
            XCTAssertEqual(KindDetector.kind(forText: input), expected, "input: \(input)")
        }
    }

    func testColorValues() throws {
        let red = try XCTUnwrap(ColorParser.parse("#f00"))
        XCTAssertEqual(red, .init(red: 1, green: 0, blue: 0, alpha: 1))
        let half = try XCTUnwrap(ColorParser.parse("#00ff0080"))
        XCTAssertEqual(half.green, 1)
        XCTAssertEqual(half.alpha, 128.0 / 255, accuracy: 0.0001)
        let green = try XCTUnwrap(ColorParser.parse("hsl(120, 100%, 50%)"))
        XCTAssertEqual(green.red, 0, accuracy: 0.0001)
        XCTAssertEqual(green.green, 1, accuracy: 0.0001)
        XCTAssertEqual(green.blue, 0, accuracy: 0.0001)
        let pct = try XCTUnwrap(ColorParser.parse("rgb(100%, 50%, 0%)"))
        XCTAssertEqual(pct.green, 0.5, accuracy: 0.0001)
    }

    func testBrowserURLOnlyForHTTPAndHTTPS() {
        func link(_ s: String) -> ClipEntry { ClipEntry(kind: .link, text: s) }
        XCTAssertEqual(KindDetector.browserURL(for: link("https://example.com"))?.host, "example.com")
        XCTAssertNotNil(KindDetector.browserURL(for: link("http://example.com/x")))
        XCTAssertNil(KindDetector.browserURL(for: link("mailto:a@example.com")))
        XCTAssertNil(KindDetector.browserURL(for: link("file:///Applications/Calculator.app")))
        XCTAssertNil(KindDetector.browserURL(for: link("javascript:alert(1)")))
        // Kind must also be .link: a text entry holding a URL is not opened.
        XCTAssertNil(KindDetector.browserURL(for: ClipEntry(kind: .text, text: "https://example.com")))
    }
}
